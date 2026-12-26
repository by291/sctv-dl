package com.sctv.dl.core.media.di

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
 * Hilt DI providers for `:core:media`.
 */
@Module
@InstallIn(SingletonComponent::class)
object MediaModule {

    @Provides
    @Singleton
    @PlaybackScope
    fun providePlaybackScope(): CoroutineScope =
        CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
}
