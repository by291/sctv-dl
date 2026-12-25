package com.sctv.dl.core.network

import javax.inject.Qualifier

/**
 * Qualifies the shared baseline [okhttp3.OkHttpClient] used for metadata API requests (via Ktor)
 * and image loading (via Coil 3).
 *
 * Configured with conservative metadata timeouts (`connectTimeout = 15s`, `readTimeout = 20s`)
 * and strict redirect denial (`followRedirects = false`, `followSslRedirects = false`).
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class BaseOkHttp

/**
 * Qualifies the media-streaming [okhttp3.OkHttpClient] derived from [BaseOkHttp] via
 * `newBuilder()`, sharing the exact same [okhttp3.ConnectionPool] and [okhttp3.Dispatcher].
 *
 * Configured with a longer read timeout (`30s`), strict redirect denial, and
 * [TrustedRefererInterceptor] for Media3 playback and resumable MP4 downloads.
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class MediaOkHttp
