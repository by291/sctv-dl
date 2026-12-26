package com.sctv.dl

import android.app.Application
import androidx.hilt.work.HiltWorkerFactory
import androidx.work.Configuration
import coil3.ImageLoader
import coil3.PlatformContext
import coil3.SingletonImageLoader
import coil3.network.okhttp.OkHttpNetworkFetcherFactory
import coil3.request.crossfade
import com.sctv.dl.core.data.di.MediaOkHttp
import dagger.hilt.android.HiltAndroidApp
import javax.inject.Inject
import okhttp3.OkHttpClient

/**
 * Root Hilt application configuring on-demand Hilt-backed WorkManager initialization and a shared
 * Coil 3 [ImageLoader] wired to `@MediaOkHttp` so upstream cover images receive the required
 * `TrustedRefererInterceptor` while sharing the process-wide OkHttp connection pool.
 */
@HiltAndroidApp
class SctvApplication : Application(), Configuration.Provider, SingletonImageLoader.Factory {

    @Inject
    lateinit var workerFactory: HiltWorkerFactory

    @Inject
    @MediaOkHttp
    lateinit var mediaOkHttpClient: OkHttpClient

    override val workManagerConfiguration: Configuration
        get() = Configuration.Builder()
            .setWorkerFactory(workerFactory)
            .build()

    override fun newImageLoader(context: PlatformContext): ImageLoader =
        ImageLoader.Builder(context)
            .components {
                add(OkHttpNetworkFetcherFactory(callFactory = { mediaOkHttpClient }))
            }
            .crossfade(true)
            .build()
}
