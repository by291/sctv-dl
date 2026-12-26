package com.sctv.dl.core.data.di

import com.sctv.dl.core.data.media.DefaultMediaSourceResolver
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.repository.ContentResolverUriAvailabilityChecker
import com.sctv.dl.core.data.repository.DefaultDownloadRepository
import com.sctv.dl.core.data.repository.DefaultPreferencesRepository
import com.sctv.dl.core.data.repository.DefaultProgrammeRepository
import com.sctv.dl.core.data.repository.DefaultSavedVideoRepository
import com.sctv.dl.core.data.repository.DefaultWatchHistoryRepository
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.LocalUriAvailabilityChecker
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

/**
 * Binds `:core:data` repository contracts, local URI verification, and the local-first playback
 * source resolver into the singleton Hilt graph.
 */
@Module
@InstallIn(SingletonComponent::class)
abstract class DataModule {

    @Binds
    @Singleton
    abstract fun bindProgrammeRepository(
        impl: DefaultProgrammeRepository,
    ): ProgrammeRepository

    @Binds
    @Singleton
    abstract fun bindWatchHistoryRepository(
        impl: DefaultWatchHistoryRepository,
    ): WatchHistoryRepository

    @Binds
    @Singleton
    abstract fun bindSavedVideoRepository(
        impl: DefaultSavedVideoRepository,
    ): SavedVideoRepository

    @Binds
    @Singleton
    abstract fun bindPreferencesRepository(
        impl: DefaultPreferencesRepository,
    ): PreferencesRepository

    @Binds
    @Singleton
    abstract fun bindDownloadRepository(
        impl: DefaultDownloadRepository,
    ): DownloadRepository

    @Binds
    @Singleton
    abstract fun bindLocalUriAvailabilityChecker(
        impl: ContentResolverUriAvailabilityChecker,
    ): LocalUriAvailabilityChecker

    @Binds
    @Singleton
    abstract fun bindMediaSourceResolver(
        impl: DefaultMediaSourceResolver,
    ): MediaSourceResolver
}
