package com.sctv.dl.navigation

import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.player.PlaybackQueueItem
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SctvBackStackTest {

    private fun sampleQueueItem(
        programmeId: String = "prog-1",
        programmeName: String = "四川新闻联播",
        dateId: String = "date-1",
        broadcastDate: String? = "2026-12-25",
        contentId: String = "vid-1",
        isOfflineOnly: Boolean = false,
    ): PlaybackQueueItem = PlaybackQueueItem(
        programmeId = programmeId,
        programmeName = programmeName,
        dateId = dateId,
        broadcastDate = broadcastDate,
        content = ProgrammeContent(
            id = contentId,
            title = "测试视频 $contentId",
            coverUrl = null,
            videoUrl = if (isOfflineOnly) null else "https://example.com/$contentId.mp4",
            standardVideoUrl = null,
            pubTime = null,
            playable = !isOfflineOnly,
        ),
        isOfflineOnly = isOfflineOnly,
    )

    @Test
    fun switchingTopLevelTabsPreservesPerTabStackState() {
        val controller = SctvBackStackController()

        assertEquals(HomeKey, controller.state.currentTab)
        assertEquals(listOf(HomeKey), controller.state.currentStack)
        assertTrue(controller.state.showTopLevelNav)

        // Push Settings inside Home tab, then switch to Downloads and History.
        controller.push(SettingsKey)
        assertEquals(listOf(HomeKey, SettingsKey), controller.state.currentStack)
        assertFalse(controller.state.showTopLevelNav)

        controller.selectTab(DownloadsKey)
        assertEquals(DownloadsKey, controller.state.currentTab)
        assertEquals(listOf(DownloadsKey), controller.state.currentStack)
        assertTrue(controller.state.showTopLevelNav)

        controller.push(WatchKey(programmeId = "prog-dl", dateId = "date-dl", offlineContentId = "off-1"))
        assertEquals(2, controller.state.currentStack.size)
        assertFalse(controller.state.showTopLevelNav)

        controller.selectTab(HistoryKey)
        assertEquals(HistoryKey, controller.state.currentTab)
        assertEquals(listOf(HistoryKey), controller.state.currentStack)
        assertTrue(controller.state.showTopLevelNav)

        // Returning to Home and Downloads restores each tab's preserved stack.
        controller.selectTab(HomeKey)
        assertEquals(listOf(HomeKey, SettingsKey), controller.state.currentStack)
        assertFalse(controller.state.showTopLevelNav)

        controller.selectTab(DownloadsKey)
        assertEquals(
            listOf(
                DownloadsKey,
                WatchKey(programmeId = "prog-dl", dateId = "date-dl", offlineContentId = "off-1"),
            ),
            controller.state.currentStack,
        )
        assertFalse(controller.state.showTopLevelNav)
    }

    @Test
    fun pushingWatchKeyHidesTopLevelNavAndPoppingReturnsToOriginatingTab() {
        val controller = SctvBackStackController()
        val watchKey = WatchKey(programmeId = "prog-9", dateId = "date-9", videoId = "vid-9")

        controller.selectTab(HistoryKey)
        assertTrue(controller.state.showTopLevelNav)

        controller.push(watchKey)
        assertEquals(listOf(HistoryKey, watchKey), controller.state.currentStack)
        assertFalse(controller.state.showTopLevelNav)

        val popped = controller.pop()
        assertTrue(popped)
        assertEquals(HistoryKey, controller.state.currentTab)
        assertEquals(listOf(HistoryKey), controller.state.currentStack)
        assertTrue(controller.state.showTopLevelNav)
    }

    @Test
    fun poppingNonHomeTabRootReturnsToHomeKeyBeforeExiting() {
        val controller = SctvBackStackController()
        controller.selectTab(DownloadsKey)

        val poppedToHome = controller.pop()
        assertTrue(poppedToHome)
        assertEquals(HomeKey, controller.state.currentTab)
        assertEquals(listOf(HomeKey), controller.state.currentStack)

        val poppedAtRoot = controller.pop()
        assertFalse(poppedAtRoot)
        assertEquals(listOf(HomeKey), controller.state.currentStack)
    }

    @Test
    fun openActivePlaybackActivatesExistingWatchKeyWithoutDuplicating() {
        val controller = SctvBackStackController()
        val initialItem = sampleQueueItem(programmeId = "prog-1", dateId = "date-1", contentId = "vid-1")
        val initialWatchKey = initialItem.toWatchKey()

        controller.push(initialWatchKey)
        assertEquals(listOf(HomeKey, initialWatchKey), controller.state.currentStack)

        // Same active item keeps the single WatchKey entry intact.
        controller.openActivePlayback(initialItem)
        assertEquals(listOf(HomeKey, initialWatchKey), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })

        // Auto-advance to a new episode updates the existing WatchKey in place without stacking.
        val nextItem = sampleQueueItem(programmeId = "prog-1", dateId = "date-1", contentId = "vid-2")
        controller.openActivePlayback(nextItem)
        assertEquals(listOf(HomeKey, nextItem.toWatchKey()), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })

        // Popping Watch returns directly to Home.
        assertTrue(controller.pop())
        assertEquals(listOf(HomeKey), controller.state.currentStack)
    }

    @Test
    fun openActivePlaybackUnwindsEntriesAboveExistingWatchKey() {
        val controller = SctvBackStackController()
        val item = sampleQueueItem(programmeId = "prog-2", dateId = "date-2", contentId = "vid-2")

        controller.push(WatchKey(programmeId = "prog-2", dateId = "date-2", videoId = "vid-1"))
        controller.push(SettingsKey)

        controller.openActivePlayback(item)
        assertEquals(listOf(HomeKey, item.toWatchKey()), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })
        assertFalse(controller.state.showTopLevelNav)
    }

    @Test
    fun openActivePlaybackPushesWatchKeyWhenNoneExistsAndIgnoresNull() {
        val controller = SctvBackStackController()

        controller.openActivePlayback(null)
        assertEquals(listOf(HomeKey), controller.state.currentStack)

        val offlineItem = sampleQueueItem(
            programmeId = "prog-off",
            dateId = "date-off",
            contentId = "off-42",
            isOfflineOnly = true,
        )
        controller.openActivePlayback(offlineItem)
        assertEquals(
            listOf(
                HomeKey,
                WatchKey(
                    programmeId = "prog-off",
                    dateId = "date-off",
                    offlineContentId = "off-42",
                ),
            ),
            controller.state.currentStack,
        )
        assertFalse(controller.state.showTopLevelNav)
    }

    @Test
    fun replaceTopSwapsOfflineWatchForOnlineWithoutStackingTwoWatchScreens() {
        val controller = SctvBackStackController()
        controller.selectTab(DownloadsKey)
        controller.push(WatchKey(programmeId = "prog-1", dateId = "date-1", offlineContentId = "vid-1"))

        val onlineKey = WatchKey(programmeId = "prog-1", dateId = "date-1", videoId = "vid-1")
        controller.replaceTop(onlineKey)

        assertEquals(listOf(DownloadsKey, onlineKey), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })

        assertTrue(controller.pop())
        assertEquals(listOf(DownloadsKey), controller.state.currentStack)
        assertTrue(controller.state.showTopLevelNav)
    }

    @Test
    fun backStackStateRoundTripsThroughJsonSerialization() {
        val original = SctvBackStackState(
            currentTab = DownloadsKey,
            homeStack = listOf(HomeKey, SettingsKey),
            downloadsStack = listOf(
                DownloadsKey,
                WatchKey(
                    programmeId = "1234567890123456789",
                    dateId = "9876543210987654321",
                    dateFallback = "2026-12-25",
                    videoId = "5555555555555555555",
                    offlineContentId = null,
                ),
            ),
            historyStack = listOf(HistoryKey),
        )

        val json = Json { ignoreUnknownKeys = true }
        val encoded = json.encodeToString(SctvBackStackState.serializer(), original)
        val decoded = json.decodeFromString(SctvBackStackState.serializer(), encoded)

        assertEquals(original, decoded)
    }
}
