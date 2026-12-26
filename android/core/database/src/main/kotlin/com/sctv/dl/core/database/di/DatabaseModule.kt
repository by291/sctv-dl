package com.sctv.dl.core.database.di

import android.content.Context
import androidx.room.Room
import com.sctv.dl.core.database.SctvDatabase
import com.sctv.dl.core.database.dao.DownloadTaskDao
import com.sctv.dl.core.database.dao.SavedVideoDao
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
 * Destructive fallback is intentionally omitted so schema bumps always supply explicit
 * migrations rather than wiping user watch history, bookmarks, or download records.
 */
@Module
@InstallIn(SingletonComponent::class)
object DatabaseModule {

    /**
     * Builds the singleton on-device Room database instance with explicit schema migrations.
     */
    @Provides
    @Singleton
    fun provideSctvDatabase(
        @ApplicationContext context: Context,
    ): SctvDatabase = Room.databaseBuilder(
        context,
        SctvDatabase::class.java,
        SctvDatabase.DATABASE_NAME,
    )
        .addMigrations(SctvDatabase.MIGRATION_1_2)
        .build()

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

    /**
     * Exposes [SavedVideoDao] from the shared database instance.
     */
    @Provides
    fun provideSavedVideoDao(database: SctvDatabase): SavedVideoDao = database.savedVideoDao()
}
