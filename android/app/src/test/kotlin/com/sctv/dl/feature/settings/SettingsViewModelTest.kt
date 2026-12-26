package com.sctv.dl.feature.settings

import app.cash.turbine.test
import com.sctv.dl.core.data.repository.PreferencesRepository
import com.sctv.dl.core.data.repository.ProgrammeRepository
import com.sctv.dl.core.model.BroadcastDate
import com.sctv.dl.core.model.CachedSearchClip
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

@OptIn(ExperimentalCoroutinesApi::class)
class SettingsViewModelTest {

    private val testDispatcher = StandardTestDispatcher()

    @BeforeEach
    fun setUp() {
        Dispatchers.setMain(testDispatcher)
    }

    @AfterEach
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun `updates theme dynamic color speed auto-play download quality and wifi-only preferences`() =
        runTest(testDispatcher) {
            val prefsRepo = FakePreferencesRepository()
            val programmeRepo = FakeProgrammeRepository()
            val viewModel = SettingsViewModel(
                preferencesRepository = prefsRepo,
                programmeRepository = programmeRepo,
                imageCacheClearer = FakeImageCacheClearer()
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                viewModel.uiState.collect {}
            }
            advanceUntilIdle()

            viewModel.setThemeMode(ThemeMode.DARK)
            viewModel.setUseDynamicColor(true)
            viewModel.setDefaultPlaybackSpeed(1.5f)
            viewModel.setAutoPlay(false)
            viewModel.setAutoPlayNext(false)
            viewModel.setDefaultDownloadQuality(DownloadQuality.STANDARD)
            viewModel.setWifiOnlyDownloads(true)
            advanceUntilIdle()

            val prefs = viewModel.uiState.value.preferences
            assertEquals(ThemeMode.DARK, prefs.themeMode)
            assertTrue(prefs.useDynamicColor)
            assertEquals(1.5f, prefs.defaultPlaybackSpeed)
            assertFalse(prefs.autoPlay)
            assertFalse(prefs.autoPlayNext)
            assertEquals(DownloadQuality.STANDARD, prefs.defaultDownloadQuality)
            assertTrue(prefs.wifiOnlyDownloads)
        }

    @Test
    fun `clearCache clears metadata and image caches and emits confirmation snackbar`() = runTest(testDispatcher) {
        val programmeRepo = FakeProgrammeRepository()
        val imageCacheClearer = FakeImageCacheClearer()
        val viewModel = SettingsViewModel(
            preferencesRepository = FakePreferencesRepository(),
            programmeRepository = programmeRepo,
            imageCacheClearer = imageCacheClearer
        )
        advanceUntilIdle()

        viewModel.snackbarMessages.test {
            viewModel.clearCache()
            advanceUntilIdle()

            assertEquals("已清除缓存", awaitItem())
        }

        assertEquals(1, programmeRepo.clearMetadataCacheCalls)
        assertEquals(1, imageCacheClearer.clearCalls)
        assertFalse(viewModel.uiState.value.isClearingCache)
    }

    private class FakeImageCacheClearer : ImageCacheClearer {
        var clearCalls = 0
        override suspend fun clear() {
            clearCalls += 1
        }
    }

    private class FakePreferencesRepository(initial: UserPreferences = UserPreferences()) : PreferencesRepository {

        private val state = MutableStateFlow(initial)
        override val preferences: Flow<UserPreferences> = state.asStateFlow()

        override suspend fun setThemeMode(mode: ThemeMode) {
            state.update { it.copy(themeMode = mode) }
        }

        override suspend fun setUseDynamicColor(enabled: Boolean) {
            state.update { it.copy(useDynamicColor = enabled) }
        }

        override suspend fun togglePinnedProgramme(programmeId: String) {
            state.update { current ->
                val updated = if (programmeId in current.pinnedProgrammeIds) {
                    current.pinnedProgrammeIds - programmeId
                } else {
                    current.pinnedProgrammeIds + programmeId
                }
                current.copy(pinnedProgrammeIds = updated)
            }
        }

        override suspend fun setDefaultPlaybackSpeed(speed: Float) {
            state.update { it.copy(defaultPlaybackSpeed = speed) }
        }

        override suspend fun setAutoPlay(enabled: Boolean) {
            state.update { it.copy(autoPlay = enabled) }
        }

        override suspend fun setAutoPlayNext(enabled: Boolean) {
            state.update { it.copy(autoPlayNext = enabled) }
        }

        override suspend fun setDefaultDownloadQuality(quality: DownloadQuality) {
            state.update { it.copy(defaultDownloadQuality = quality) }
        }

        override suspend fun setWifiOnlyDownloads(enabled: Boolean) {
            state.update { it.copy(wifiOnlyDownloads = enabled) }
        }
    }

    private class FakeProgrammeRepository : ProgrammeRepository {
        var clearMetadataCacheCalls = 0
        private val _cachedSearchClips = MutableStateFlow<List<CachedSearchClip>>(emptyList())
        override val cachedSearchClips: StateFlow<List<CachedSearchClip>> =
            _cachedSearchClips.asStateFlow()

        override suspend fun getProgrammes(forceRefresh: Boolean): List<Programme> = emptyList()
        override suspend fun getDates(programmeId: String, forceRefresh: Boolean): List<BroadcastDate> = emptyList()
        override suspend fun getContents(
            programmeId: String,
            dateId: String,
            forceRefresh: Boolean
        ): List<ProgrammeContent> = emptyList()

        override fun clearMetadataCache() {
            clearMetadataCacheCalls += 1
            _cachedSearchClips.value = emptyList()
        }
    }
}
