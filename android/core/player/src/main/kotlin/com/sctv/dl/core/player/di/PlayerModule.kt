package com.sctv.dl.core.player.di

import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import javax.inject.Qualifier

/**
 * Qualifies the process-scoped [kotlinx.coroutines.CoroutineScope] used by
 * [com.sctv.dl.core.player.PlaybackCoordinator] for periodic progress persistence and playback
 * transitions.
 */
@Qualifier
@Retention(AnnotationRetention.BINARY)
annotation class PlaybackScope

/**
 * Hilt module placeholder for `:core:player`.
 *
 * `PlaybackCoordinator` and `AndroidPlaybackServiceBridge` use constructor injection with
 * `@Singleton`; this module provides the qualified [PlaybackScope] coroutine scope so
 * background persistence jobs are isolated and testable.
 */
@Module
@InstallIn(SingletonComponent::class)
object PlayerModule {

    @dagger.Provides
    @javax.inject.Singleton
    @PlaybackScope
    fun providePlaybackScope(): kotlinx.coroutines.CoroutineScope =
        kotlinx.coroutines.CoroutineScope(
            kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.Main.immediate,
        )
}
