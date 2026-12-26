package com.sctv.dl.feature.settings

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import coil3.SingletonImageLoader
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Clears Coil 3 image caches behind a tiny abstraction so [SettingsViewModel] stays JVM-testable.
 */
interface ImageCacheClearer {
    /** Clears both in-memory and disk-backed image caches safely off the main thread. */
    suspend fun clear()
}

/**
 * Default [ImageCacheClearer] delegating to Coil 3's [SingletonImageLoader].
 */
@Singleton
class CoilImageCacheClearer @Inject constructor(
    @ApplicationContext private val context: Context,
) : ImageCacheClearer {

    override suspend fun clear() {
        val imageLoader = SingletonImageLoader.get(context)
        imageLoader.memoryCache?.clear()
        withContext(Dispatchers.IO) {
            imageLoader.diskCache?.clear()
        }
    }
}

/**
 * Hilt binding exposing [CoilImageCacheClearer] inside `SingletonComponent`.
 */
@Module
@InstallIn(SingletonComponent::class)
abstract class SettingsModule {
    @Binds
    abstract fun bindImageCacheClearer(impl: CoilImageCacheClearer): ImageCacheClearer
}

/**
 * Immutable UI snapshot consumed by [SettingsScreen].
 */
data class SettingsUiState(
    val preferences: UserPreferences = UserPreferences(),
    val isClearingCache: Boolean = false,
    val storageDirectoryLabel: String = STORAGE_DIRECTORY_LABEL,
) {
    companion object {
        const val STORAGE_DIRECTORY_LABEL = "Movies/SCTV"
    }
}

/**
 * State holder for appearance, playback, download, and cache preferences.
 */
@HiltViewModel
class SettingsViewModel @Inject constructor(
    private val preferencesRepository: PreferencesRepository,
    private val programmeRepository: ProgrammeRepository,
    private val imageCacheClearer: ImageCacheClearer,
) : ViewModel() {

    private val isClearingCacheFlow = MutableStateFlow(false)
    private val _snackbarMessages = MutableSharedFlow<String>(extraBufferCapacity = 4)

    /** One-shot confirmation messages such as cache clearance results. */
    val snackbarMessages: SharedFlow<String> = _snackbarMessages.asSharedFlow()

    /** Latest persisted user preferences paired with cache-clear progress state. */
    val uiState: StateFlow<SettingsUiState> = combine(
        preferencesRepository.preferences,
        isClearingCacheFlow,
    ) { preferences, isClearingCache ->
        SettingsUiState(
            preferences = preferences,
            isClearingCache = isClearingCache,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = SettingsUiState(),
    )

    /** Persists the selected Material 3 appearance [mode]. */
    fun setThemeMode(mode: ThemeMode) {
        viewModelScope.launch {
            preferencesRepository.setThemeMode(mode)
        }
    }

    /** Toggles between SCTV Crimson and Material You wallpaper-derived dynamic color. */
    fun setUseDynamicColor(enabled: Boolean) {
        viewModelScope.launch {
            preferencesRepository.setUseDynamicColor(enabled)
        }
    }

    /** Persists the default playback [speed] applied to newly opened episodes. */
    fun setDefaultPlaybackSpeed(speed: Float) {
        viewModelScope.launch {
            preferencesRepository.setDefaultPlaybackSpeed(speed)
        }
    }

    /** Toggles whether opening or switching videos starts playback automatically. */
    fun setAutoPlay(enabled: Boolean) {
        viewModelScope.launch {
            preferencesRepository.setAutoPlay(enabled)
        }
    }

    /** Toggles automatic advance to the next episode on completion. */
    fun setAutoPlayNext(enabled: Boolean) {
        viewModelScope.launch {
            preferencesRepository.setAutoPlayNext(enabled)
        }
    }

    /** Persists the preferred MP4 stream [quality] for newly queued offline downloads. */
    fun setDefaultDownloadQuality(quality: DownloadQuality) {
        viewModelScope.launch {
            preferencesRepository.setDefaultDownloadQuality(quality)
        }
    }

    /** Restricts offline downloads to unmetered Wi-Fi networks when [enabled] is `true`. */
    fun setWifiOnlyDownloads(enabled: Boolean) {
        viewModelScope.launch {
            preferencesRepository.setWifiOnlyDownloads(enabled)
        }
    }

    /**
     * Clears both the in-memory programme metadata cache and Coil 3 memory/disk image caches, then
     * emits `"已清除缓存"`.
     */
    fun clearCache() {
        if (isClearingCacheFlow.value) {
            return
        }

        viewModelScope.launch {
            isClearingCacheFlow.value = true
            try {
                programmeRepository.clearMetadataCache()
                imageCacheClearer.clear()
                _snackbarMessages.emit("已清除缓存")
            } finally {
                isClearingCacheFlow.value = false
            }
        }
    }

    companion object {
        val SUPPORTED_PLAYBACK_SPEEDS: List<Float> = listOf(0.75f, 1.0f, 1.25f, 1.5f, 2.0f)
    }
}
