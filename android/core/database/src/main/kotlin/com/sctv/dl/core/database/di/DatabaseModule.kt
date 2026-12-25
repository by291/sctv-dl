package com.sctv.dl.core.database.di

import android.content.Context
import androidx.room.Room
import com.sctv.dl.core.database.SctvDatabase
import com.sctv.dl.core.database.dao.DownloadTaskDao
import com.sctv.dl.core.database.dao.WatchHistoryDao
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

/**
 * Provides the singleton [SctvDatabase] and its DAOs across the application graph.
 *
 * Destructive fallback is intentionally omitted so future schema bumps must supply explicit
 * migrations rather than wiping user watch history or download records.
 */
@Module
@InstallIn(SingletonComponent::class)
object DatabaseModule {

    /**
     * Builds the singleton on-device Room database instance.
     */
    @Provides
    @Singleton
    fun provideSctvDatabase(
        @ApplicationContext context: Context,
    ): SctvDatabase = Room.databaseBuilder(
        context,
        SctvDatabase::class.java,
        SctvDatabase.DATABASE_NAME,
    ).build()

    /**
     * Exposes [WatchHistoryDao] from the shared database instance.
     */
    @Provides
    fun provideWatchHistoryDao(database: SctvDatabase): WatchHistoryDao = database.watchHistoryDao()

    /**
     * Exposes [DownloadTaskDao] from the shared database instance.
     */
    @Provides
    fun provideDownloadTaskDao(database: SctvDatabase): DownloadTaskDao = database.downloadTaskDao()
}
