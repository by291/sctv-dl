package com.sctv.dl.core.media.di

import com.sctv.dl.core.media.download.AppFilesStagingDirectory
import com.sctv.dl.core.media.download.DefaultSctvDownloadManager
import com.sctv.dl.core.media.download.DownloadStagingDirectory
import com.sctv.dl.core.media.download.DownloadWorkScheduler
import com.sctv.dl.core.media.download.MediaStoreVideoPublisher
import com.sctv.dl.core.media.download.SctvDownloadManager
import com.sctv.dl.core.media.download.VideoPublisher
import com.sctv.dl.core.media.download.WorkManagerDownloadWorkScheduler
import dagger.Binds
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import javax.inject.Qualifier
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

/**
 * Qualifies the process-scoped main-thread [CoroutineScope] used by
 * [com.sctv.dl.core.media.player.PlaybackCoordinator] so ExoPlayer interactions stay safely on
 * `Dispatchers.Main.immediate`.
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class PlaybackScope

/**
 * Hilt DI providers and bindings for `:core:media` (playback engine and resumable download stack).
 */
@Module
@InstallIn(SingletonComponent::class)
abstract class MediaModule {

    @Binds
    @Singleton
    abstract fun bindVideoPublisher(
        impl: MediaStoreVideoPublisher,
    ): VideoPublisher

    @Binds
    @Singleton
    abstract fun bindSctvDownloadManager(
        impl: DefaultSctvDownloadManager,
    ): SctvDownloadManager

    @Binds
    @Singleton
    abstract fun bindDownloadWorkScheduler(
        impl: WorkManagerDownloadWorkScheduler,
    ): DownloadWorkScheduler

    @Binds
    @Singleton
    abstract fun bindDownloadStagingDirectory(
        impl: AppFilesStagingDirectory,
    ): DownloadStagingDirectory

    companion object {

        @Provides
        @Singleton
        @PlaybackScope
        fun providePlaybackScope(): CoroutineScope =
            CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    }
}
