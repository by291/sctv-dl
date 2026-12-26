package com.sctv.dl.core.data.cache

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async

/**
 * Bounded in-memory LRU TTL cache with singleflight request coalescing.
 *
 * Key invariants (aligned with `packages/server/src/cache/ttl-cache.ts`):
 * - Concurrent non-refresh misses for the same key share a single in-flight [Deferred] hosted on
 *   [scope], so cancelling one waiting caller never aborts the upstream request for siblings.
 * - [LinkedHashMap] insertion order tracks recency (head = LRU, tail = MRU). Every unexpired cache
 *   hit promotes its entry to the tail; capacity enforcement purges expired entries before LRU
 *   eviction so dead entries never displace live hot keys.
 * - Failed loads are never cached, allowing subsequent callers to retry immediately.
 * - A monotonic `sequence` version and `clearEpoch` prevent slower older loads from overwriting
 *   newer entries, clearing newer in-flight slots, or repopulating the cache after [clear].
 *
 * A fine-grained in-memory monitor lock protects only nanosecond map transitions (never holding
 * the lock across `loader()` or `Deferred.await()`), allowing [clear] and [snapshotValues] to
 * remain synchronous and atomic without `runBlocking`.
 */
class SingleflightTtlCache<K, V> internal constructor(
    private val maxEntries: Int,
    private val nowMs: () -> Long,
    private val scope: CoroutineScope,
    private val onJoinInFlight: ((K) -> Unit)?,
) {

    constructor(
        maxEntries: Int = DEFAULT_MAX_ENTRIES,
        nowMs: () -> Long = System::currentTimeMillis,
        scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.IO),
    ) : this(
        maxEntries = maxEntries,
        nowMs = nowMs,
        scope = scope,
        onJoinInFlight = null,
    )

    private val lock = Any()
    private val entries = LinkedHashMap<K, CacheEntry<V>>()
    private val inFlight = HashMap<K, InFlightEntry<V>>()
    private var sequence = 0L
    private var clearEpoch = 0L

    init {
        require(maxEntries >= 1) { "maxEntries must be at least 1" }
    }

    /**
     * Returns an unexpired cached value for [key], joins an active in-flight load for the same
     * key, or launches [loader] on [scope] and caches the resolved result for [ttlMs].
     *
     * When [forceRefresh] is `true`, both cached entries and active in-flight loads are bypassed
     * so a fresh upstream fetch runs immediately.
     *
     * Optional [onCommit] executes on [scope] strictly after a fresh load commits into the cache
     * (never on cache hits or superseded/cleared loads), keeping secondary index updates off the
     * caller's thread.
     */
    suspend fun getOrLoad(
        key: K,
        ttlMs: Long,
        forceRefresh: Boolean = false,
        onCommit: ((V) -> Unit)? = null,
        loader: suspend () -> V,
    ): V {
        val selected = synchronized(lock) {
            val currentTime = nowMs()

            if (!forceRefresh) {
                val cached = entries[key]
                if (cached != null) {
                    if (cached.expiresAtMs > currentTime) {
                        // Promote to the MRU tail so active keys survive eviction.
                        entries.remove(key)
                        entries[key] = cached
                        return@synchronized LookupResult.Hit(cached.value)
                    }
                    entries.remove(key)
                }

                val active = inFlight[key]
                if (active != null) {
                    return@synchronized LookupResult.Joined(active.deferred)
                }
            }

            val version = ++sequence
            val epoch = clearEpoch

            // Start lazily so the in-flight slot is registered before loader() runs or throws.
            val deferred = scope.async(start = CoroutineStart.LAZY) {
                try {
                    val value = loader()
                    val committed = synchronized(lock) {
                        commitIfLatest(
                            key = key,
                            value = value,
                            ttlMs = ttlMs,
                            version = version,
                            epoch = epoch,
                        )
                    }
                    if (committed) {
                        onCommit?.invoke(value)
                    }
                    value
                } finally {
                    synchronized(lock) {
                        // Only remove our own slot; a concurrent forceRefresh may have replaced it.
                        if (inFlight[key]?.version == version) {
                            inFlight.remove(key)
                        }
                    }
                }
            }

            inFlight[key] = InFlightEntry(deferred = deferred, version = version)
            LookupResult.Started(deferred)
        }

        return when (selected) {
            is LookupResult.Hit -> selected.value
            is LookupResult.Joined -> {
                // Notify outside the lock so test barriers can signal safely without deadlock risk.
                onJoinInFlight?.invoke(key)
                selected.deferred.await()
            }
            is LookupResult.Started -> {
                selected.deferred.start()
                selected.deferred.await()
            }
        }
    }

    /**
     * Clears all cached entries and active coalescing slots immediately, invalidating any older
     * in-flight loads so they cannot repopulate stale entries on completion.
     */
    fun clear() {
        synchronized(lock) {
            clearEpoch += 1L
            entries.clear()
            inFlight.clear()
        }
    }

    /**
     * Returns an immutable snapshot of all currently unexpired cached entries in LRU-to-MRU order.
     */
    fun snapshotValues(): Map<K, V> = synchronized(lock) {
        val currentTime = nowMs()
        val snapshot = LinkedHashMap<K, V>()
        val iterator = entries.entries.iterator()

        while (iterator.hasNext()) {
            val (key, entry) = iterator.next()
            if (entry.expiresAtMs > currentTime) {
                snapshot[key] = entry.value
            } else {
                iterator.remove()
            }
        }

        snapshot
    }

    private fun commitIfLatest(
        key: K,
        value: V,
        ttlMs: Long,
        version: Long,
        epoch: Long,
    ): Boolean {
        if (ttlMs <= 0L || epoch != clearEpoch) {
            return false
        }

        val active = inFlight[key]
        if (active != null && active.version > version) {
            return false
        }

        val existing = entries[key]
        if (existing != null && existing.version > version) {
            return false
        }

        val currentTime = nowMs()

        // Re-insert so the freshly committed value sits at the MRU tail.
        entries.remove(key)
        entries[key] = CacheEntry(
            value = value,
            expiresAtMs = currentTime + ttlMs,
            version = version,
        )

        enforceCapacity(currentTime)
        return true
    }

    private fun enforceCapacity(currentTime: Long) {
        if (entries.size <= maxEntries) {
            return
        }

        val cleanupIterator = entries.entries.iterator()
        while (cleanupIterator.hasNext()) {
            if (cleanupIterator.next().value.expiresAtMs <= currentTime) {
                cleanupIterator.remove()
            }
        }

        while (entries.size > maxEntries && entries.isNotEmpty()) {
            val oldestKey = entries.entries.first().key
            val _ = entries.remove(oldestKey)
        }
    }

    private data class CacheEntry<V>(
        val value: V,
        val expiresAtMs: Long,
        val version: Long,
    )

    private data class InFlightEntry<V>(
        val deferred: Deferred<V>,
        val version: Long,
    )

    private sealed interface LookupResult<out V> {
        data class Hit<V>(val value: V) : LookupResult<V>
        data class Joined<V>(val deferred: Deferred<V>) : LookupResult<V>
        data class Started<V>(val deferred: Deferred<V>) : LookupResult<V>
    }

    companion object {
        /** Default upper bound on retained cache entries. */
        const val DEFAULT_MAX_ENTRIES = 512
    }
}
