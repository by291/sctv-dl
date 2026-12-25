package com.sctv.dl.core.datastore.di

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.preferencesDataStoreFile
import com.sctv.dl.core.datastore.createSctvPreferencesDataStore
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

/**
 * Provides the singleton Preferences [DataStore] backed by `sctv_preferences.preferences_pb`.
 */
@Module
@InstallIn(SingletonComponent::class)
object DataStoreModule {

    private const val PREFERENCES_FILE_NAME = "sctv_preferences"

    /**
     * Creates the singleton [DataStore] with corruption recovery enabled.
     */
    @Provides
    @Singleton
    fun providePreferencesDataStore(
        @ApplicationContext context: Context,
    ): DataStore<Preferences> = createSctvPreferencesDataStore(
        produceFile = { context.preferencesDataStoreFile(PREFERENCES_FILE_NAME) },
        scope = CoroutineScope(Dispatchers.IO + SupervisorJob()),
    )
}
