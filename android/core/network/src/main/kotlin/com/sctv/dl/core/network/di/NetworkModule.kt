package com.sctv.dl.core.network.di

import com.sctv.dl.core.model.DEFAULT_REQUEST_TIMEOUT_MS
import com.sctv.dl.core.network.BaseOkHttp
import com.sctv.dl.core.network.KtorUpstreamProgrammeDataSource
import com.sctv.dl.core.network.MediaOkHttp
import com.sctv.dl.core.network.TrustedRefererInterceptor
import com.sctv.dl.core.network.UpstreamProgrammeDataSource
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.plugins.HttpTimeout
import java.util.concurrent.TimeUnit
import javax.inject.Singleton
import okhttp3.OkHttpClient

/**
 * Provides the unified OkHttp/Ktor networking stack for metadata, image loading, playback, and
 * offline MP4 downloads.
 *
 * A single underlying [okhttp3.ConnectionPool] and [okhttp3.Dispatcher] are shared across the
 * whole process by deriving [MediaOkHttp] from [BaseOkHttp] via `newBuilder()` and passing
 * [BaseOkHttp] directly into the Ktor `OkHttp` engine.
 */
@Module
@InstallIn(SingletonComponent::class)
object NetworkModule {

    private const val CONNECT_TIMEOUT_SECONDS = 15L
    private const val BASE_READ_TIMEOUT_SECONDS = 20L
    private const val MEDIA_READ_TIMEOUT_SECONDS = 30L
    private const val CONNECT_TIMEOUT_MS = CONNECT_TIMEOUT_SECONDS * 1_000L

    /**
     * Baseline [OkHttpClient] shared by Ktor metadata requests and Coil 3 image loading.
     */
    @Provides
    @Singleton
    @BaseOkHttp
    fun provideBaseOkHttpClient(): OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(CONNECT_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .readTimeout(BASE_READ_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .build()

    /**
     * Media [OkHttpClient] derived from [baseClient] so Media3 playback and resumable MP4
     * downloads share its exact connection pool and dispatcher while adding [TrustedRefererInterceptor]
     * and a longer streaming read timeout.
     */
    @Provides
    @Singleton
    @MediaOkHttp
    fun provideMediaOkHttpClient(
        @BaseOkHttp baseClient: OkHttpClient,
    ): OkHttpClient = baseClient.newBuilder()
        .readTimeout(MEDIA_READ_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .addInterceptor(TrustedRefererInterceptor())
        .build()

    /**
     * Ktor metadata [HttpClient] backed by the shared [BaseOkHttp] client with redirect following
     * disabled and explicit 20-second request timeouts enforced.
     */
    @Provides
    @Singleton
    fun provideKtorHttpClient(
        @BaseOkHttp baseClient: OkHttpClient,
    ): HttpClient = HttpClient(OkHttp) {
        followRedirects = false
        expectSuccess = false

        engine {
            preconfigured = baseClient
            config {
                followRedirects(false)
                followSslRedirects(false)
            }
        }

        install(HttpTimeout) {
            connectTimeoutMillis = CONNECT_TIMEOUT_MS
            requestTimeoutMillis = DEFAULT_REQUEST_TIMEOUT_MS
            socketTimeoutMillis = DEFAULT_REQUEST_TIMEOUT_MS
        }
    }

    /**
     * Binds the default upstream metadata data source backed by Ktor.
     */
    @Provides
    @Singleton
    fun provideUpstreamProgrammeDataSource(
        httpClient: HttpClient,
    ): UpstreamProgrammeDataSource = KtorUpstreamProgrammeDataSource(httpClient)
}
