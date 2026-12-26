package com.sctv.dl.core.datastore

import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.floatPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import app.cash.turbine.test
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.UserPreferences
import java.io.File
import java.nio.file.Path
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class SctvPreferencesDataSourceTest {

    @TempDir
    lateinit var tempDir: Path

    @Test
    fun `emits expected default preferences when store is empty`() = runTest {
        val dataSource = createDataSource("defaults.preferences_pb")

        val prefs = dataSource.preferences.first()
        assertEquals(ThemeMode.SYSTEM, prefs.themeMode)
        assertFalse(prefs.useDynamicColor)
        assertEquals(emptyList<String>(), prefs.pinnedProgrammeIds)
        assertEquals(1.0f, prefs.defaultPlaybackSpeed)
        assertTrue(prefs.autoPlay)
        assertTrue(prefs.autoPlayNext)
        assertEquals(DownloadQuality.ORIGINAL, prefs.defaultDownloadQuality)
        assertFalse(prefs.wifiOnlyDownloads)
        assertEquals(UserPreferences(), prefs)
    }

    @Test
    fun `persists all scalar preference mutators`() = runTest {
        val dataSource = createDataSource("mutators.preferences_pb")

        dataSource.preferences.test {
            assertEquals(UserPreferences(), awaitItem())

            dataSource.setThemeMode(ThemeMode.DARK)
            assertEquals(ThemeMode.DARK, awaitItem().themeMode)

            dataSource.setUseDynamicColor(true)
            assertTrue(awaitItem().useDynamicColor)

            dataSource.setDefaultPlaybackSpeed(1.5f)
            assertEquals(1.5f, awaitItem().defaultPlaybackSpeed)

            dataSource.setAutoPlay(false)
            assertFalse(awaitItem().autoPlay)

            dataSource.setAutoPlayNext(false)
            assertFalse(awaitItem().autoPlayNext)

            dataSource.setDefaultDownloadQuality(DownloadQuality.STANDARD)
            assertEquals(DownloadQuality.STANDARD, awaitItem().defaultDownloadQuality)

            dataSource.setWifiOnlyDownloads(true)
            assertTrue(awaitItem().wifiOnlyDownloads)

            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `togglePinnedProgramme preserves insertion order and removes cleanly on unpin`() = runTest {
        val dataSource = createDataSource("pinned.preferences_pb")

        dataSource.togglePinnedProgramme("1890000000000000001")
        dataSource.togglePinnedProgramme("1890000000000000002")
        dataSource.togglePinnedProgramme("1890000000000000003")
        assertEquals(
            listOf(
                "1890000000000000001",
                "1890000000000000002",
                "1890000000000000003",
            ),
            dataSource.preferences.first().pinnedProgrammeIds,
        )

        // Unpinning the middle item preserves the relative order of the remaining items.
        dataSource.togglePinnedProgramme("1890000000000000002")
        assertEquals(
            listOf("1890000000000000001", "1890000000000000003"),
            dataSource.preferences.first().pinnedProgrammeIds,
        )

        // Re-pinning appends to the end cleanly without duplicating.
        dataSource.togglePinnedProgramme("1890000000000000002")
        assertEquals(
            listOf(
                "1890000000000000001",
                "1890000000000000003",
                "1890000000000000002",
            ),
            dataSource.preferences.first().pinnedProgrammeIds,
        )

        // Blank IDs are ignored.
        dataSource.togglePinnedProgramme("   ")
        assertEquals(
            listOf(
                "1890000000000000001",
                "1890000000000000003",
                "1890000000000000002",
            ),
            dataSource.preferences.first().pinnedProgrammeIds,
        )

        // Unpinning everything restores an empty list.
        dataSource.togglePinnedProgramme("1890000000000000001")
        dataSource.togglePinnedProgramme("1890000000000000003")
        dataSource.togglePinnedProgramme("1890000000000000002")
        assertEquals(emptyList<String>(), dataSource.preferences.first().pinnedProgrammeIds)
    }

    @Test
    fun `falls back safely for unrecognized enum values and invalid playback speed`() = runTest {
        val file = tempDir.resolve("fallback.preferences_pb").toFile()
        val dataStore = createSctvPreferencesDataStore(
            produceFile = { file },
            scope = backgroundScope,
        )
        dataStore.edit { prefs ->
            prefs[stringPreferencesKey("theme_mode")] = "NEON_FUTURE"
            prefs[stringPreferencesKey("default_download_quality")] = "LOSSLESS_8K"
            prefs[floatPreferencesKey("default_playback_speed")] = Float.NaN
        }

        val dataSource = SctvPreferencesDataSource(dataStore)
        val result = dataSource.preferences.first()
        assertEquals(ThemeMode.SYSTEM, result.themeMode)
        assertEquals(DownloadQuality.ORIGINAL, result.defaultDownloadQuality)
        assertEquals(1.0f, result.defaultPlaybackSpeed)
    }

    @Test
    fun `recovers from corrupt preferences file via ReplaceFileCorruptionHandler`() = runTest {
        val corruptFile: File = tempDir.resolve("corrupt.preferences_pb").toFile()
        corruptFile.writeBytes(byteArrayOf(0x00, 0xFF.toByte(), 0x7F, 0x12, 0x34, 0x56))

        val dataSource = createDataSource(corruptFile)
        assertEquals(UserPreferences(), dataSource.preferences.first())

        // Verify the recovered store remains writable for subsequent updates.
        dataSource.setThemeMode(ThemeMode.LIGHT)
        dataSource.togglePinnedProgramme("1890000000000000099")
        val updated = dataSource.preferences.first()
        assertEquals(ThemeMode.LIGHT, updated.themeMode)
        assertEquals(listOf("1890000000000000099"), updated.pinnedProgrammeIds)
    }

    private fun TestScope.createDataSource(fileName: String): SctvPreferencesDataSource =
        createDataSource(tempDir.resolve(fileName).toFile())

    private fun TestScope.createDataSource(file: File): SctvPreferencesDataSource {
        val dataStore = createSctvPreferencesDataStore(
            produceFile = { file },
            scope = backgroundScope,
        )
        return SctvPreferencesDataSource(dataStore)
    }
}
