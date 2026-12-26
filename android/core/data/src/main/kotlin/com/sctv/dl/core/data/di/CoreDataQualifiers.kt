package com.sctv.dl.core.data.di

import javax.inject.Qualifier

/**
 * Qualifies the process-wide [kotlinx.coroutines.CoroutineScope] backed by a `SupervisorJob`
 * and shared across caches, DataStore, and broadcast receivers instead of ad-hoc unowned scopes.
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class ApplicationScope

/**
 * Qualifies the shared baseline [okhttp3.OkHttpClient] used for upstream metadata API requests.
 *
 * Configured with conservative metadata timeouts (`connectTimeout = 15s`, `readTimeout = 20s`)
 * and strict redirect denial (`followRedirects = false`, `followSslRedirects = false`).
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class BaseOkHttp

/**
 * Qualifies the media [okhttp3.OkHttpClient] derived from [BaseOkHttp] via `newBuilder()`,
 * sharing its exact [okhttp3.ConnectionPool] and [okhttp3.Dispatcher] while adding
 * [com.sctv.dl.core.data.network.TrustedRefererInterceptor] and a 30s read timeout for Media3
 * playback, resumable MP4 downloads, and Coil cover-image loading.
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class MediaOkHttp

/**
 * Monotonic millisecond clock used for cache TTLs, transfer-speed sampling, and UI/DB write
 * throttling so NTP or manual wall-clock adjustments can never stall timers or corrupt TTLs.
 */
fun interface MonotonicClock {
    /** Returns a monotonically non-decreasing timestamp in milliseconds. */
    fun elapsedMs(): Long
}
