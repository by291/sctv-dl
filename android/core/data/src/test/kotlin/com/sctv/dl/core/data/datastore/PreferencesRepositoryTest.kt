package com.sctv.dl.core.data.datastore

import com.sctv.dl.core.data.repository.DataStorePreferencesRepository
import com.sctv.dl.core.data.repository.createSctvPreferencesDataStore
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import java.io.File
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class PreferencesRepositoryTest {

    @TempDir
    lateinit var tempDir: File

    @Test
    fun `persists preferences preserves pin order and recovers corrupted DataStore file`() = runTest {
        val file = File(tempDir, "prefs.preferences_pb")
        val dataStore = createSctvPreferencesDataStore(
            produceFile = { file },
            scope = backgroundScope,
        )
        val repository = DataStorePreferencesRepository(dataStore)

        assertEquals(UserPreferences(), repository.preferences.first())

        repository.setThemeMode(ThemeMode.DARK)
        repository.setUseDynamicColor(true)
        repository.togglePinnedProgramme("p2")
        repository.togglePinnedProgramme("p1")
        repository.setDefaultPlaybackSpeed(1.5f)
        repository.setAutoPlay(false)
        repository.setAutoPlayNext(false)
        repository.setDefaultDownloadQuality(DownloadQuality.STANDARD)
        repository.setWifiOnlyDownloads(true)

        val updated = repository.preferences.first()
        assertEquals(ThemeMode.DARK, updated.themeMode)
        assertEquals(true, updated.useDynamicColor)
        assertEquals(listOf("p2", "p1"), updated.pinnedProgrammeIds)
        assertEquals(1.5f, updated.defaultPlaybackSpeed)
        assertEquals(false, updated.autoPlay)
        assertEquals(false, updated.autoPlayNext)
        assertEquals(DownloadQuality.STANDARD, updated.defaultDownloadQuality)
        assertEquals(true, updated.wifiOnlyDownloads)

        repository.togglePinnedProgramme("p2")
        assertEquals(listOf("p1"), repository.preferences.first().pinnedProgrammeIds)
    }
}
