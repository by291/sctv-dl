package com.sctv.dl.core.data.di

import android.content.Context
import android.os.SystemClock
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.preferencesDataStoreFile
import androidx.room.Room
import com.sctv.dl.core.data.database.SctvDatabase
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.dao.SavedVideoDao
import com.sctv.dl.core.data.database.dao.WatchHistoryDao
import com.sctv.dl.core.data.media.DefaultMediaSourceResolver
import com.sctv.dl.core.data.media.MediaSourceResolver
import com.sctv.dl.core.data.network.OkHttpUpstreamProgrammeDataSource
import com.sctv.dl.core.data.network.TrustedRefererInterceptor
import com.sctv.dl.core.data.network.UpstreamProgrammeDataSource
import com.sctv.dl.core.data.repository.ContentResolverUriAvailabilityChecker
import com.sctv.dl.core.data.repository.DataStorePreferencesRepository
import com.sctv.dl.core.data.repository.DefaultDownloadRepository
import com.sctv.dl.core.data.repository.DefaultProgrammeRepository
import com.sctv.dl.core.data.repository.DefaultSavedVideoRepository
import com.sctv.dl.core.data.repository.DefaultWatchHistoryRepository
import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.data.repository.LocalUriAvailabilityChecker
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.data.repository.SavedVideoRepository
import com.sctv.dl.core.data.repository.WatchHistoryRepository
import com.sctv.dl.core.data.repository.createSctvPreferencesDataStore
import dagger.Binds
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import java.util.concurrent.TimeUnit
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import okhttp3.OkHttpClient

/**
 * Provides unified `:core:data` infrastructure: process-wide `@ApplicationScope`,
 * [MonotonicClock], shared `@BaseOkHttp` / `@MediaOkHttp` clients, Room v1 database,
 * Preferences DataStore, and repository bindings.
 */
@Module
@InstallIn(SingletonComponent::class)
object DataProvidersModule {

    private const val CONNECT_TIMEOUT_SECONDS = 15L
    private const val BASE_READ_TIMEOUT_SECONDS = 20L
    private const val MEDIA_READ_TIMEOUT_SECONDS = 30L
    private const val PREFERENCES_FILE_NAME = "sctv_preferences"

    @Provides
    @Singleton
    @ApplicationScope
    fun provideApplicationScope(): CoroutineScope =
        CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @Provides
    @Singleton
    fun provideMonotonicClock(): MonotonicClock = MonotonicClock(SystemClock::elapsedRealtime)

    @Provides
    @Singleton
    @BaseOkHttp
    fun provideBaseOkHttpClient(): OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(CONNECT_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .readTimeout(BASE_READ_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .build()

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

    @Provides
    @Singleton
    fun provideSctvDatabase(
        @ApplicationContext context: Context,
    ): SctvDatabase = Room.databaseBuilder(
        context = context,
        klass = SctvDatabase::class.java,
        name = SctvDatabase.DATABASE_NAME,
    )
        .fallbackToDestructiveMigration(dropAllTables = true)
        .build()

    @Provides
    @Singleton
    fun provideWatchHistoryDao(database: SctvDatabase): WatchHistoryDao =
        database.watchHistoryDao()

    @Provides
    @Singleton
    fun provideDownloadTaskDao(database: SctvDatabase): DownloadTaskDao =
        database.downloadTaskDao()

    @Provides
    @Singleton
    fun provideSavedVideoDao(database: SctvDatabase): SavedVideoDao =
        database.savedVideoDao()

    @Provides
    @Singleton
    fun providePreferencesDataStore(
        @ApplicationContext context: Context,
        @ApplicationScope applicationScope: CoroutineScope,
    ): DataStore<Preferences> = createSctvPreferencesDataStore(
        produceFile = { context.preferencesDataStoreFile(PREFERENCES_FILE_NAME) },
        scope = applicationScope,
    )
}

/**
 * Binds `:core:data` repository contracts, upstream data source, local URI verification,
 * and the local-first playback source resolver into the singleton Hilt graph.
 */
@Module
@InstallIn(SingletonComponent::class)
abstract class DataModule {

    @Binds
    @Singleton
    abstract fun bindUpstreamProgrammeDataSource(
        impl: OkHttpUpstreamProgrammeDataSource,
    ): UpstreamProgrammeDataSource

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
        impl: DataStorePreferencesRepository,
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
