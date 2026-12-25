package com.sctv.dl.core.data.cache

import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.delay
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class SingleflightTtlCacheTest {

    @Test
    fun `rejects non-positive maxEntries`() {
        assertThrows(IllegalArgumentException::class.java) {
            SingleflightTtlCache<String, String>(maxEntries = 0)
        }
        assertThrows(IllegalArgumentException::class.java) {
            SingleflightTtlCache<String, String>(maxEntries = -5)
        }
    }

    @Test
    fun `coalesces concurrent misses for the same key into a single loader call`() = runTest {
        val now = AtomicLong(1_000L)
        val cache = SingleflightTtlCache<String, String>(maxEntries = 10, nowMs = now::get)
        val calls = AtomicInteger(0)
        val started = CompletableDeferred<Unit>()
        val gate = CompletableDeferred<String>()

        val first = async(Dispatchers.Default) {
            cache.getOrLoad("programmes", ttlMs = 60_000L) {
                calls.incrementAndGet()
                started.complete(Unit)
                gate.await()
            }
        }
        started.await()

        val others = (1..4).map {
            async(Dispatchers.Default) {
                cache.getOrLoad("programmes", ttlMs = 60_000L) {
                    calls.incrementAndGet()
                    "unexpected"
                }
            }
        }

        // Give sibling coroutines a moment to register on the shared in-flight Deferred.
        delay(50L)
        gate.complete("payload-v1")

        val results = listOf(first).plus(others).awaitAll()
        assertEquals(List(5) { "payload-v1" }, results)
        assertEquals(1, calls.get())
    }

    @Test
    fun `cancelling one caller does not abort a shared in-flight load`() = runTest {
        val now = AtomicLong(1_000L)
        val cache = SingleflightTtlCache<String, String>(maxEntries = 10, nowMs = now::get)
        val calls = AtomicInteger(0)
        val started = CompletableDeferred<Unit>()
        val gate = CompletableDeferred<String>()

        val cancelledCaller = async(Dispatchers.Default) {
            cache.getOrLoad("dates:p1", ttlMs = 60_000L) {
                calls.incrementAndGet()
                started.complete(Unit)
                gate.await()
            }
        }
        started.await()

        val survivingCaller = async(Dispatchers.Default) {
            cache.getOrLoad("dates:p1", ttlMs = 60_000L) {
                calls.incrementAndGet()
                "should-not-run"
            }
        }

        delay(50L)
        cancelledCaller.cancel()
        val cancelledResult = runCatching { cancelledCaller.await() }
        assertTrue(cancelledResult.exceptionOrNull() is CancellationException)

        gate.complete("shared-result")
        assertEquals("shared-result", survivingCaller.await())
        assertEquals(1, calls.get())
        assertEquals(mapOf("dates:p1" to "shared-result"), cache.snapshotValues())
    }

    @Test
    fun `refetches after TTL expiration and skips caching when ttlMs is non-positive`() = runTest {
        val now = AtomicLong(1_000L)
        val cache = SingleflightTtlCache<String, Int>(maxEntries = 10, nowMs = now::get)
        val calls = AtomicInteger(0)

        assertEquals(1, cache.getOrLoad("k", ttlMs = 5_000L) { calls.incrementAndGet() })
        now.set(5_999L)
        assertEquals(1, cache.getOrLoad("k", ttlMs = 5_000L) { calls.incrementAndGet() })

        now.set(6_000L)
        assertEquals(2, cache.getOrLoad("k", ttlMs = 5_000L) { calls.incrementAndGet() })
        assertEquals(2, calls.get())

        assertEquals(3, cache.getOrLoad("zero-ttl", ttlMs = 0L) { calls.incrementAndGet() })
        assertEquals(4, cache.getOrLoad("zero-ttl", ttlMs = 0L) { calls.incrementAndGet() })
        assertEquals(mapOf("k" to 2), cache.snapshotValues())
    }

    @Test
    fun `forceRefresh bypasses cache and older in-flight load cannot overwrite newer result`() = runTest {
        val now = AtomicLong(1_000L)
        val cache = SingleflightTtlCache<String, String>(maxEntries = 10, nowMs = now::get)
        val oldStarted = CompletableDeferred<Unit>()
        val oldGate = CompletableDeferred<String>()
        val newStarted = CompletableDeferred<Unit>()
        val newGate = CompletableDeferred<String>()

        val oldLoad = async(Dispatchers.Default) {
            cache.getOrLoad("k", ttlMs = 60_000L) {
                oldStarted.complete(Unit)
                oldGate.await()
            }
        }
        oldStarted.await()

        val refreshedLoad = async(Dispatchers.Default) {
            cache.getOrLoad("k", ttlMs = 60_000L, forceRefresh = true) {
                newStarted.complete(Unit)
                newGate.await()
            }
        }
        newStarted.await()

        newGate.complete("fresh")
        assertEquals("fresh", refreshedLoad.await())

        oldGate.complete("stale")
        assertEquals("stale", oldLoad.await())

        assertEquals("fresh", cache.getOrLoad("k", ttlMs = 60_000L) { "unexpected" })
        assertEquals(mapOf("k" to "fresh"), cache.snapshotValues())
    }

    @Test
    fun `failures are not cached so subsequent calls retry`() = runTest {
        val cache = SingleflightTtlCache<String, String>(maxEntries = 10, nowMs = { 1_000L })
        val attempts = AtomicInteger(0)

        val failure = runCatching {
            cache.getOrLoad("flaky", ttlMs = 60_000L) {
                attempts.incrementAndGet()
                throw IllegalStateException("boom")
            }
        }
        assertTrue(failure.exceptionOrNull() is IllegalStateException)

        val recovered = cache.getOrLoad("flaky", ttlMs = 60_000L) {
            attempts.incrementAndGet()
            "ok"
        }
        assertEquals("ok", recovered)
        assertEquals(2, attempts.get())
    }

    @Test
    fun `clear empties cached values and prevents prior in-flight loads from repopulating`() = runTest {
        val now = AtomicLong(1_000L)
        val cache = SingleflightTtlCache<String, String>(maxEntries = 10, nowMs = now::get)
        val started = CompletableDeferred<Unit>()
        val gate = CompletableDeferred<String>()

        cache.getOrLoad("existing", ttlMs = 60_000L) { "v1" }
        val inFlight = async(Dispatchers.Default) {
            cache.getOrLoad("pending", ttlMs = 60_000L) {
                started.complete(Unit)
                gate.await()
            }
        }
        started.await()

        cache.clear()
        assertEquals(emptyMap<String, String>(), cache.snapshotValues())

        gate.complete("stale-after-clear")
        assertEquals("stale-after-clear", inFlight.await())
        assertEquals(emptyMap<String, String>(), cache.snapshotValues())
    }

    @Test
    fun `evicts expired entries before LRU entries and promotes cache hits`() = runTest {
        val now = AtomicLong(0L)
        val cache = SingleflightTtlCache<String, String>(maxEntries = 2, nowMs = now::get)

        cache.getOrLoad("a", ttlMs = 1_000L) { "A" }
        cache.getOrLoad("b", ttlMs = 10_000L) { "B" }

        // Expire "a" only; inserting "c" should purge expired "a" rather than evicting live "b".
        now.set(1_500L)
        cache.getOrLoad("c", ttlMs = 10_000L) { "C" }
        assertEquals(mapOf("b" to "B", "c" to "C"), cache.snapshotValues())

        // Touch "b" so "c" becomes least recently used, then insert "d".
        assertEquals("B", cache.getOrLoad("b", ttlMs = 10_000L) { "unexpected" })
        cache.getOrLoad("d", ttlMs = 10_000L) { "D" }
        assertEquals(mapOf("b" to "B", "d" to "D"), cache.snapshotValues())
    }
}
