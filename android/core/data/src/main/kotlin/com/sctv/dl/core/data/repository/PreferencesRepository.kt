package com.sctv.dl.core.data.repository

import androidx.datastore.core.DataStore
import androidx.datastore.core.handlers.ReplaceFileCorruptionHandler
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.floatPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import java.io.File
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map

/**
 * Shared factory constructing the Preferences [DataStore] with corruption recovery.
 */
internal fun createSctvPreferencesDataStore(
    produceFile: () -> File,
    scope: CoroutineScope,
): DataStore<Preferences> = PreferenceDataStoreFactory.create(
    corruptionHandler = ReplaceFileCorruptionHandler { emptyPreferences() },
    scope = scope,
    produceFile = produceFile,
)

/**
 * Repository exposing typed user preferences and atomic preference mutators directly over
 * Jetpack Preferences DataStore (without an extra pass-through DataSource wrapper).
 */
interface PreferencesRepository {

    /** Streams the latest persisted [UserPreferences]. */
    val preferences: Flow<UserPreferences>

    /** Persists the user-selected Material 3 appearance [mode]. */
    suspend fun setThemeMode(mode: ThemeMode)

    /** Toggles whether Android dynamic color overrides the default SCTV Crimson palette. */
    suspend fun setUseDynamicColor(enabled: Boolean)

    /** Pins [programmeId] at the end of the ordered list, or removes it if already pinned. */
    suspend fun togglePinnedProgramme(programmeId: String)

    /** Persists the default playback [speed] used when opening a new episode. */
    suspend fun setDefaultPlaybackSpeed(speed: Float)

    /** Persists whether opening or switching videos starts playback automatically. */
    suspend fun setAutoPlay(enabled: Boolean)

    /** Persists whether playback automatically advances to the next episode on completion. */
    suspend fun setAutoPlayNext(enabled: Boolean)

    /** Persists the preferred MP4 stream [quality] for newly queued offline downloads. */
    suspend fun setDefaultDownloadQuality(quality: DownloadQuality)

    /** Persists whether downloads should be restricted to unmetered (Wi-Fi) networks. */
    suspend fun setWifiOnlyDownloads(enabled: Boolean)
}

/**
 * DataStore-backed [PreferencesRepository].
 *
 * Pinned programme IDs are serialized as a comma-separated string rather than
 * `stringSetPreferencesKey` because Android's preferences `Set<String>` does not preserve pin order.
 */
@Singleton
class DataStorePreferencesRepository @Inject constructor(
    private val dataStore: DataStore<Preferences>,
) : PreferencesRepository {

    override val preferences: Flow<UserPreferences> = dataStore.data
        .catch { exception ->
            if (exception is IOException) {
                emit(emptyPreferences())
            } else {
                throw exception
            }
        }
        .map { prefs -> prefs.toUserPreferences() }

    override suspend fun setThemeMode(mode: ThemeMode) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.THEME_MODE] = mode.name
        }
    }

    override suspend fun setUseDynamicColor(enabled: Boolean) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.USE_DYNAMIC_COLOR] = enabled
        }
    }

    override suspend fun togglePinnedProgramme(programmeId: String) {
        val normalizedId = programmeId.trim()
        if (normalizedId.isEmpty()) {
            return
        }

        dataStore.edit { prefs ->
            val current = decodeOrderedIds(prefs[PreferencesKeys.PINNED_PROGRAMME_IDS])
            val updated = if (normalizedId in current) {
                current - normalizedId
            } else {
                current + normalizedId
            }

            if (updated.isEmpty()) {
                prefs.remove(PreferencesKeys.PINNED_PROGRAMME_IDS)
            } else {
                prefs[PreferencesKeys.PINNED_PROGRAMME_IDS] = encodeOrderedIds(updated)
            }
        }
    }

    override suspend fun setDefaultPlaybackSpeed(speed: Float) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.DEFAULT_PLAYBACK_SPEED] = speed
        }
    }

    override suspend fun setAutoPlay(enabled: Boolean) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.AUTO_PLAY] = enabled
        }
    }

    override suspend fun setAutoPlayNext(enabled: Boolean) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.AUTO_PLAY_NEXT] = enabled
        }
    }

    override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.DEFAULT_DOWNLOAD_QUALITY] = quality.name
        }
    }

    override suspend fun setWifiOnlyDownloads(enabled: Boolean) {
        dataStore.edit { prefs ->
            prefs[PreferencesKeys.WIFI_ONLY_DOWNLOADS] = enabled
        }
    }

    private fun Preferences.toUserPreferences(): UserPreferences {
        val themeMode = this[PreferencesKeys.THEME_MODE]
            ?.let { raw -> ThemeMode.entries.firstOrNull { it.name == raw } }
            ?: DEFAULT_PREFERENCES.themeMode

        val defaultDownloadQuality = this[PreferencesKeys.DEFAULT_DOWNLOAD_QUALITY]
            ?.let { raw -> DownloadQuality.entries.firstOrNull { it.name == raw } }
            ?: DEFAULT_PREFERENCES.defaultDownloadQuality

        val playbackSpeed = this[PreferencesKeys.DEFAULT_PLAYBACK_SPEED]
            ?.takeIf { it.isFinite() && it > 0f }
            ?: DEFAULT_PREFERENCES.defaultPlaybackSpeed

        return UserPreferences(
            themeMode = themeMode,
            useDynamicColor = this[PreferencesKeys.USE_DYNAMIC_COLOR]
                ?: DEFAULT_PREFERENCES.useDynamicColor,
            pinnedProgrammeIds = decodeOrderedIds(this[PreferencesKeys.PINNED_PROGRAMME_IDS]),
            defaultPlaybackSpeed = playbackSpeed,
            autoPlay = this[PreferencesKeys.AUTO_PLAY] ?: DEFAULT_PREFERENCES.autoPlay,
            autoPlayNext = this[PreferencesKeys.AUTO_PLAY_NEXT] ?: DEFAULT_PREFERENCES.autoPlayNext,
            defaultDownloadQuality = defaultDownloadQuality,
            wifiOnlyDownloads = this[PreferencesKeys.WIFI_ONLY_DOWNLOADS]
                ?: DEFAULT_PREFERENCES.wifiOnlyDownloads,
        )
    }

    private fun encodeOrderedIds(ids: List<String>): String =
        ids.map(String::trim)
            .filter(String::isNotEmpty)
            .distinct()
            .joinToString(PINNED_IDS_DELIMITER)

    private fun decodeOrderedIds(raw: String?): List<String> =
        raw?.split(PINNED_IDS_DELIMITER)
            ?.map(String::trim)
            ?.filter(String::isNotEmpty)
            ?.distinct()
            .orEmpty()

    private object PreferencesKeys {
        val THEME_MODE = stringPreferencesKey("theme_mode")
        val USE_DYNAMIC_COLOR = booleanPreferencesKey("use_dynamic_color")
        val PINNED_PROGRAMME_IDS = stringPreferencesKey("pinned_programme_ids")
        val DEFAULT_PLAYBACK_SPEED = floatPreferencesKey("default_playback_speed")
        val AUTO_PLAY = booleanPreferencesKey("auto_play")
        val AUTO_PLAY_NEXT = booleanPreferencesKey("auto_play_next")
        val DEFAULT_DOWNLOAD_QUALITY = stringPreferencesKey("default_download_quality")
        val WIFI_ONLY_DOWNLOADS = booleanPreferencesKey("wifi_only_downloads")
    }

    private companion object {
        const val PINNED_IDS_DELIMITER = ","
        val DEFAULT_PREFERENCES = UserPreferences()
    }
}
