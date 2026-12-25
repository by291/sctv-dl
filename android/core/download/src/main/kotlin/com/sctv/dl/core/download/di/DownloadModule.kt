package com.sctv.dl.core.download.di

import com.sctv.dl.core.download.AppFilesStagingDirectory
import com.sctv.dl.core.download.DefaultSctvDownloadManager
import com.sctv.dl.core.download.DownloadStagingDirectory
import com.sctv.dl.core.download.DownloadWorkScheduler
import com.sctv.dl.core.download.MediaStoreVideoPublisher
import com.sctv.dl.core.download.SctvDownloadManager
import com.sctv.dl.core.download.VideoPublisher
import com.sctv.dl.core.download.WorkManagerDownloadWorkScheduler
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

/**
 * Hilt bindings exposing the resumable download engine, queue scheduler, staging path resolver,
 * and `MediaStore` publisher across feature modules and `:app`.
 */
@Module
@InstallIn(SingletonComponent::class)
abstract class DownloadModule {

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
}
