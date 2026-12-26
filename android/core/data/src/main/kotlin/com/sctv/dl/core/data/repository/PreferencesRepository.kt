package com.sctv.dl.core.data.repository

import com.sctv.dl.core.datastore.SctvPreferencesDataSource
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow

/**
 * Repository exposing typed user preferences and atomic preference mutators.
 */
interface PreferencesRepository {

    /**
     * Streams the latest persisted [UserPreferences].
     */
    val preferences: Flow<UserPreferences>

    /**
     * Persists the user-selected Material 3 appearance [mode].
     */
    suspend fun setThemeMode(mode: ThemeMode)

    /**
     * Toggles whether Android dynamic color overrides the default SCTV Crimson palette.
     */
    suspend fun setUseDynamicColor(enabled: Boolean)

    /**
     * Pins [programmeId] at the end of the ordered list, or removes it if already pinned.
     */
    suspend fun togglePinnedProgramme(programmeId: String)

    /**
     * Persists the default playback [speed] used when opening a new episode.
     */
    suspend fun setDefaultPlaybackSpeed(speed: Float)

    /**
     * Persists whether opening or switching videos starts playback automatically.
     */
    suspend fun setAutoPlay(enabled: Boolean)

    /**
     * Persists whether playback automatically advances to the next episode on completion.
     */
    suspend fun setAutoPlayNext(enabled: Boolean)

    /**
     * Persists the preferred MP4 stream [quality] for newly queued offline downloads.
     */
    suspend fun setDefaultDownloadQuality(quality: DownloadQuality)

    /**
     * Persists whether downloads should be restricted to unmetered (Wi-Fi) networks.
     */
    suspend fun setWifiOnlyDownloads(enabled: Boolean)
}

/**
 * DataStore-backed [PreferencesRepository] forwarding operations to [SctvPreferencesDataSource].
 */
@Singleton
class DefaultPreferencesRepository @Inject constructor(
    private val dataSource: SctvPreferencesDataSource,
) : PreferencesRepository {

    override val preferences: Flow<UserPreferences> = dataSource.preferences

    override suspend fun setThemeMode(mode: ThemeMode) {
        dataSource.setThemeMode(mode)
    }

    override suspend fun setUseDynamicColor(enabled: Boolean) {
        dataSource.setUseDynamicColor(enabled)
    }

    override suspend fun togglePinnedProgramme(programmeId: String) {
        dataSource.togglePinnedProgramme(programmeId)
    }

    override suspend fun setDefaultPlaybackSpeed(speed: Float) {
        dataSource.setDefaultPlaybackSpeed(speed)
    }

    override suspend fun setAutoPlay(enabled: Boolean) {
        dataSource.setAutoPlay(enabled)
    }

    override suspend fun setAutoPlayNext(enabled: Boolean) {
        dataSource.setAutoPlayNext(enabled)
    }

    override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {
        dataSource.setDefaultDownloadQuality(quality)
    }

    override suspend fun setWifiOnlyDownloads(enabled: Boolean) {
        dataSource.setWifiOnlyDownloads(enabled)
    }
}
