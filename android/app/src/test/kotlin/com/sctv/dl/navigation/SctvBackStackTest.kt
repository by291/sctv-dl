package com.sctv.dl.navigation

import com.sctv.dl.core.media.player.PlaybackQueueItem
import com.sctv.dl.core.model.Programme
import com.sctv.dl.core.model.ProgrammeContent
import com.sctv.dl.core.model.WatchHistoryEntry
import com.sctv.dl.feature.search.engine.QuickJumpAction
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

        controller.push(SettingsKey)
        assertEquals(listOf(HomeKey, SettingsKey), controller.state.currentStack)

        controller.selectTab(BookmarksKey)
        assertEquals(BookmarksKey, controller.state.currentTab)
        assertEquals(listOf(BookmarksKey), controller.state.currentStack)

        controller.selectTab(DownloadsKey)
        assertEquals(DownloadsKey, controller.state.currentTab)
        assertEquals(listOf(DownloadsKey), controller.state.currentStack)

        controller.push(WatchKey(programmeId = "prog-dl", dateId = "date-dl", offlineContentId = "off-1"))
        assertEquals(2, controller.state.currentStack.size)

        controller.selectTab(HomeKey)
        assertEquals(listOf(HomeKey, SettingsKey), controller.state.currentStack)

        controller.selectTab(DownloadsKey)
        assertEquals(
            listOf(
                DownloadsKey,
                WatchKey(programmeId = "prog-dl", dateId = "date-dl", offlineContentId = "off-1"),
            ),
            controller.state.currentStack,
        )
    }

    @Test
    fun pushingWatchKeyAndPoppingReturnsToOriginatingTab() {
        val controller = SctvBackStackController()
        val watchKey = WatchKey(programmeId = "prog-9", dateId = "date-9", videoId = "vid-9")

        controller.selectTab(BookmarksKey)
        controller.push(watchKey)
        assertEquals(listOf(BookmarksKey, watchKey), controller.state.currentStack)

        val popped = controller.pop()
        assertTrue(popped)
        assertEquals(BookmarksKey, controller.state.currentTab)
        assertEquals(listOf(BookmarksKey), controller.state.currentStack)
    }

    @Test
    fun historyRouteOperatesAsDetailScreenOnTopOfHomeAndSupportsNestedWatch() {
        val controller = SctvBackStackController()
        val watchKey = WatchKey(programmeId = "prog-7", dateId = "date-7", videoId = "vid-7")

        controller.push(HistoryKey)
        assertEquals(listOf(HomeKey, HistoryKey), controller.state.currentStack)
        assertEquals(listOf(EmptyDetailKey, HistoryKey), controller.state.toDetailOverlayStack())

        controller.push(watchKey)
        assertEquals(listOf(HomeKey, HistoryKey, watchKey), controller.state.currentStack)
        assertEquals(
            listOf(EmptyDetailKey, HistoryKey, watchKey),
            controller.state.toDetailOverlayStack(),
        )

        assertTrue(controller.pop())
        assertEquals(listOf(HomeKey, HistoryKey), controller.state.currentStack)

        assertTrue(controller.pop())
        assertEquals(listOf(HomeKey), controller.state.currentStack)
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

        controller.openActivePlayback(initialItem)
        assertEquals(listOf(HomeKey, initialWatchKey), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })

        val nextItem = sampleQueueItem(programmeId = "prog-1", dateId = "date-1", contentId = "vid-2")
        controller.openActivePlayback(nextItem)
        assertEquals(listOf(HomeKey, nextItem.toWatchKey()), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })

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
    }

    @Test
    fun backStackStateRoundTripsThroughJsonSerialization() {
        val original = SctvBackStackState(
            currentTab = DownloadsKey,
            homeStack = listOf(HomeKey, SettingsKey),
            bookmarksStack = listOf(BookmarksKey),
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
        )

        val json = Json { ignoreUnknownKeys = true }
        val encoded = json.encodeToString(SctvBackStackState.serializer(), original)
        val decoded = json.decodeFromString(SctvBackStackState.serializer(), encoded)

        assertEquals(original, decoded)
    }

    @Test
    fun openActivePlaybackAcrossTabsActivatesExistingWatchKeyWithoutDuplicating() {
        val controller = SctvBackStackController()
        val offlineWatch = WatchKey(
            programmeId = "prog-dl",
            dateId = "date-dl",
            offlineContentId = "off-1",
        )
        val activeItem = sampleQueueItem(
            programmeId = "prog-dl",
            dateId = "date-dl",
            contentId = "off-1",
            isOfflineOnly = true,
        )

        controller.selectTab(DownloadsKey)
        controller.push(offlineWatch)
        controller.push(SettingsKey)
        controller.selectTab(HomeKey)
        controller.push(SettingsKey)

        controller.openActivePlayback(activeItem)
        assertEquals(DownloadsKey, controller.state.currentTab)
        assertEquals(listOf(DownloadsKey, offlineWatch), controller.state.currentStack)
        assertEquals(1, controller.state.currentStack.count { it is WatchKey })
        assertEquals(listOf(HomeKey, SettingsKey), controller.state.stackFor(HomeKey))

        controller.selectTab(BookmarksKey)
        controller.openActivePlayback(null)
        assertEquals(DownloadsKey, controller.state.currentTab)
        assertEquals(listOf(DownloadsKey, offlineWatch), controller.state.currentStack)
    }

    @Test
    fun quickJumpActionsMapToExpectedWatchKeys() {
        val programme = Programme(
            id = "prog-100",
            name = "四川新闻联播",
            coverUrl = null,
        )
        val historyEntry = WatchHistoryEntry(
            contentId = "clip-77",
            programmeId = "prog-200",
            programmeName = "今日视点",
            dateId = "date-200",
            broadcastDate = "2026-12-24",
            title = "今日要闻",
            coverUrl = null,
            positionMs = 15_000L,
            durationMs = 120_000L,
            watchedAtEpochMs = 1_766_600_000_000L,
        )

        assertEquals(
            WatchKey(programmeId = "prog-100"),
            QuickJumpAction.OpenProgramme(programme).toWatchKey(),
        )
        assertEquals(
            WatchKey(programmeId = "prog-100", dateFallback = "2026-12-25"),
            QuickJumpAction.OpenDate(
                programmeId = "prog-100",
                programmeName = "四川新闻联播",
                isoDate = "2026-12-25",
            ).toWatchKey(),
        )
        assertEquals(
            WatchKey(programmeId = "prog-100", dateId = "date-1", videoId = "vid-9"),
            QuickJumpAction.PlayClip(
                programmeId = "prog-100",
                dateId = "date-1",
                videoId = "vid-9",
            ).toWatchKey(),
        )
        assertEquals(
            WatchKey(programmeId = "prog-200", dateId = "date-200", videoId = "clip-77"),
            QuickJumpAction.ResumeHistory(historyEntry).toWatchKey(),
        )
    }

    @Test
    fun detailOverlayStackAnchorsEmptySentinelBeneathDetailRoutes() {
        val controller = SctvBackStackController()

        assertEquals(listOf(EmptyDetailKey), controller.state.toDetailOverlayStack())

        controller.selectTab(BookmarksKey)
        assertEquals(listOf(EmptyDetailKey), controller.state.toDetailOverlayStack())

        controller.selectTab(DownloadsKey)
        assertEquals(listOf(EmptyDetailKey), controller.state.toDetailOverlayStack())

        val watchKey = WatchKey(programmeId = "prog-1", dateId = "date-1", videoId = "vid-1")
        controller.push(watchKey)
        assertEquals(listOf(EmptyDetailKey, watchKey), controller.state.toDetailOverlayStack())

        controller.pop()
        assertEquals(listOf(EmptyDetailKey), controller.state.toDetailOverlayStack())

        controller.push(SettingsKey)
        assertEquals(listOf(EmptyDetailKey, SettingsKey), controller.state.toDetailOverlayStack())

        controller.pop()
        controller.push(SearchKey)
        assertEquals(listOf(EmptyDetailKey, SearchKey), controller.state.toDetailOverlayStack())

        controller.replaceTop(watchKey)
        assertEquals(listOf(EmptyDetailKey, watchKey), controller.state.toDetailOverlayStack())
    }
}
