import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';
import 'package:sctv_mobile/core/media/ui/sctv_video_player_surface.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'watch_controller.dart';
import 'widgets/batch_download_bar.dart';
import 'widgets/date_navigator_strip.dart';
import 'widgets/episodes_list_section.dart';
import 'widgets/expandable_watch_title.dart';
import 'widgets/historical_calendar_sheet.dart';
import 'widgets/offline_watch_body.dart';
import 'widgets/watch_action_bar.dart';

/// Adaptive online/offline video watch experience featuring a sticky 16:9
/// player, PiP full-bleed mode, equal-width 3-button action bar, 10-year
/// swipeable calendar, contextual batch downloads, landscape episode drawer,
/// and tablet 2-pane mode.
class WatchScreen extends ConsumerStatefulWidget {
  /// Creates a [WatchScreen].
  const WatchScreen({
    super.key,
    required this.programmeId,
    this.dateId,
    this.dateFallback,
    this.videoId,
    this.offlineContentId,
  });

  /// Target programme identifier (may be empty in pure offline routes).
  final String programmeId;

  /// Optional specific broadcast edition identifier.
  final String? dateId;

  /// Optional requested calendar date (`YYYY-MM-DD`) supporting closest-date fallback.
  final String? dateFallback;

  /// Optional specific video/clip identifier to open.
  final String? videoId;

  /// Optional completed download `contentId` activating Offline Watch Mode.
  final String? offlineContentId;

  @override
  ConsumerState<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends ConsumerState<WatchScreen> {
  static const double _tabletBreakpoint = 600.0;

  // Stable GlobalKey keeps SctvVideoPlayerSurface (and its video texture host)
  // alive across portrait, fullscreen, PiP, and tablet reparenting.
  final GlobalKey _playerSurfaceKey = GlobalKey();
  late final SctvPlaybackController _playbackController;
  bool _isFullscreen = false;
  bool _isTitleExpanded = false;
  String _expandedTitleContentId = '';
  bool _sessionStopped = false;
  bool _replacedWithOnline = false;

  WatchRouteArgs get _params => WatchRouteArgs(
    programmeId: widget.programmeId.trim().isEmpty ? null : widget.programmeId,
    dateId: widget.dateId,
    dateFallback: widget.dateFallback,
    videoId: widget.videoId,
    offlineContentId: widget.offlineContentId,
  );

  @override
  void initState() {
    super.initState();
    // Cache controller reference so dispose() can safely stop playback after
    // Riverpod marks the widget element unmounted.
    _playbackController = ref.read(sctvPlaybackControllerProvider.notifier);
  }

  @override
  void didUpdateWidget(covariant WatchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.programmeId != widget.programmeId ||
        oldWidget.dateId != widget.dateId ||
        oldWidget.videoId != widget.videoId ||
        oldWidget.offlineContentId != widget.offlineContentId) {
      _isTitleExpanded = false;
      _expandedTitleContentId = '';
    }
  }

  @override
  void dispose() {
    if (!_replacedWithOnline) {
      _stopSessionOnce();
    }
    super.dispose();
  }

  void _stopSessionOnce() {
    if (_sessionStopped) {
      return;
    }
    _sessionStopped = true;
    unawaited(_playbackController.stopAndClearSession());
  }

  void _handleBack() {
    if (_isFullscreen) {
      setState(() => _isFullscreen = false);
      return;
    }
    _stopSessionOnce();
    if (context.canPop()) {
      context.pop();
    }
  }

  bool _isTitleExpandedFor(String contentId) =>
      _isTitleExpanded && _expandedTitleContentId == contentId;

  void _toggleTitleExpandedFor(String contentId) {
    setState(() {
      if (_isTitleExpandedFor(contentId)) {
        _isTitleExpanded = false;
        _expandedTitleContentId = '';
      } else {
        _isTitleExpanded = true;
        _expandedTitleContentId = contentId;
      }
    });
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
  }

  Future<void> _openCalendarSheet(WatchState state) async {
    final index = state.dateIndex;
    if (index == null) {
      return;
    }

    final selection = await showHistoricalCalendarSheet(
      context,
      dateIndex: index,
      selectedDate: state.selectedDate,
      selectedEditionId: state.selectedEditionId,
    );
    if (selection == null || !mounted) {
      return;
    }

    await ref
        .read(watchControllerProvider(_params).notifier)
        .selectEdition(selection.editionId, explicitDate: selection.date);
  }

  Future<void> _openFullscreenEpisodesDrawer(WatchState state) {
    // Read the queue snapshot on demand so WatchScreen never subscribes to
    // ticking playback state.
    final playback = ref.read(sctvPlaybackControllerProvider);
    final items = playback.queue;

    return showCinemaSideDrawer<void>(
      context,
      title: state.isOfflineMode ? '已下载视频' : '选集',
      width: 300,
      barrierLabel: '关闭选集',
      bodyBuilder: (dialogContext) {
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final isActive = index == playback.currentIndex;
            return ListTile(
              dense: true,
              selected: isActive,
              selectedTileColor: SctvColors.darkPrimary.withValues(alpha: 0.16),
              title: Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isActive
                      ? SctvColors.darkPrimary
                      : item.playable
                      ? Colors.white
                      : Colors.white38,
                  fontSize: 13,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              onTap: item.playable
                  ? () {
                      Navigator.of(dialogContext).pop();
                      unawaited(_playbackController.playIndex(index));
                    }
                  : null,
            );
          },
        );
      },
    );
  }

  Future<void> _handleBookmarkTap(SctvPlaybackItem item) async {
    unawaited(HapticFeedback.selectionClick());
    final saved = await ref
        .read(watchControllerProvider(_params).notifier)
        .toggleBookmark(item);
    if (!mounted) {
      return;
    }
    showAdaptiveFeedback(context, message: saved ? '已收藏' : '已取消收藏');
  }

  Future<void> _handleDownloadTap(
    SctvPlaybackItem item,
    DownloadTaskRecord? existingTask,
  ) async {
    final feedback = await ref
        .read(watchControllerProvider(_params).notifier)
        .handleDownloadAction(item: item, existingTask: existingTask);
    if (feedback != null && mounted) {
      showAdaptiveFeedback(context, message: feedback);
    }
  }

  Future<void> _handleShareTap(
    SctvPlaybackItem item,
    DownloadTaskRecord? existingTask, {
    Rect? sharePositionOrigin,
  }) async {
    try {
      await ref
          .read(watchControllerProvider(_params).notifier)
          .shareItem(
            item: item,
            existingTask: existingTask,
            sharePositionOrigin: sharePositionOrigin,
          );
    } catch (_) {
      if (mounted) {
        showAdaptiveFeedback(context, message: '分享失败，请重试');
      }
    }
  }

  Future<void> _handleEnqueueBatch() async {
    try {
      final count = await ref
          .read(watchControllerProvider(_params).notifier)
          .enqueueSelectedBatch();
      if (!mounted) {
        return;
      }
      showAdaptiveFeedback(
        context,
        message: count > 0 ? '已加入 $count 个下载任务' : '未选择可下载的视频',
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      showAdaptiveFeedback(context, message: '加入下载队列失败，请重试');
    }
  }

  void _handleLongPressPlayable(WatchState watchState, String contentId) {
    final controller = ref.read(watchControllerProvider(_params).notifier);
    if (watchState.isBatchSelecting) {
      controller.toggleBatchItem(contentId);
    } else {
      controller.enterBatchSelect(contentId);
    }
  }

  void _openOnlineFromOffline(DownloadTaskRecord activeTask) {
    if (activeTask.programmeId.trim().isEmpty) {
      return;
    }
    _replacedWithOnline = true;
    context.pushReplacement(
      SctvRoutes.watch(
        programmeId: activeTask.programmeId,
        dateId: activeTask.dateId.isNotEmpty ? activeTask.dateId : null,
        videoId: activeTask.contentId,
      ),
    );
  }

  Widget _buildPlayerSurface({
    required WatchState watchState,
    required bool hasQueue,
    required SctvPlaybackItem? activeItem,
    required bool isFullscreen,
    required bool isPipMode,
  }) {
    return SctvVideoPlayerSurface(
      key: _playerSurfaceKey,
      isFullscreen: isFullscreen,
      isPipMode: isPipMode,
      onBack: _handleBack,
      onToggleFullscreen: _toggleFullscreen,
      onDownloadCurrent: activeItem != null && !watchState.isOfflineMode
          ? () => unawaited(
              _handleDownloadTap(
                activeItem,
                ref.read(
                      watchDownloadTaskForContentProvider(activeItem.contentId),
                    ) ??
                    watchState.activeOfflineFallback,
              ),
            )
          : null,
      onOpenEpisodesDrawer: hasQueue
          ? () => unawaited(_openFullscreenEpisodesDrawer(watchState))
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final watchState = ref.watch(watchControllerProvider(_params));
    // Select only non-ticking playback metadata so WatchScreen never rebuilds
    // on playback position/buffer ticks, watch-history writes, or download ticks.
    final playbackMeta = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          currentItem: s.currentItem,
          hasQueue: s.queue.isNotEmpty,
          isPipActive: s.isPipActive,
        ),
      ),
    );

    final activeItem = _resolveActiveItem(watchState, playbackMeta.currentItem);
    final isPipActive = playbackMeta.isPipActive;
    final isTablet =
        !_isFullscreen &&
        !isPipActive &&
        MediaQuery.sizeOf(context).width >= _tabletBreakpoint;

    // In Picture-in-Picture mode render a full-bleed chrome-less player
    // preserving `_playerSurfaceKey` so the video texture never detaches.
    if (isPipActive) {
      return ColoredBox(
        key: const ValueKey<String>('watch-pip-container'),
        color: SctvExtraColors.of(context).cinemaSurface,
        child: _buildPlayerSurface(
          watchState: watchState,
          hasQueue: playbackMeta.hasQueue,
          activeItem: activeItem,
          isFullscreen: _isFullscreen,
          isPipMode: true,
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Keep status bar clock and system icons crisp white above the pure
      // cinema-black top safe area on both light and dark app themes.
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: !_isFullscreen,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) {
            if (!_replacedWithOnline) {
              _stopSessionOnce();
            }
            return;
          }
          if (_isFullscreen) {
            setState(() => _isFullscreen = false);
          }
        },
        child: Scaffold(
          body: _isFullscreen
              ? _buildPlayerSurface(
                  watchState: watchState,
                  hasQueue: playbackMeta.hasQueue,
                  activeItem: activeItem,
                  isFullscreen: true,
                  isPipMode: false,
                )
              : isTablet
              ? _buildTabletLayout(
                  context,
                  watchState: watchState,
                  hasQueue: playbackMeta.hasQueue,
                  activeItem: activeItem,
                )
              : _buildPortraitPhoneLayout(
                  context,
                  watchState: watchState,
                  hasQueue: playbackMeta.hasQueue,
                  activeItem: activeItem,
                ),
          bottomNavigationBar: BatchDownloadBar(
            visible: !_isFullscreen && watchState.isBatchSelecting,
            selectedCount: watchState.selectedBatchCount,
            onEnqueue: () => unawaited(_handleEnqueueBatch()),
          ),
        ),
      ),
    );
  }

  Widget _buildStickyPlayerBox(
    BuildContext context, {
    required WatchState watchState,
    required bool hasQueue,
    required SctvPlaybackItem? activeItem,
  }) {
    final extraColors = SctvExtraColors.of(context);

    return ColoredBox(
      key: const ValueKey<String>('watch-player-safe-box'),
      color: extraColors.cinemaSurface,
      child: SafeArea(
        bottom: false,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: _buildPlayerSurface(
            watchState: watchState,
            hasQueue: hasQueue,
            activeItem: activeItem,
            isFullscreen: false,
            isPipMode: false,
          ),
        ),
      ),
    );
  }

  Widget _buildPortraitPhoneLayout(
    BuildContext context, {
    required WatchState watchState,
    required bool hasQueue,
    required SctvPlaybackItem? activeItem,
  }) {
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

    return Column(
      children: <Widget>[
        _buildStickyPlayerBox(
          context,
          watchState: watchState,
          hasQueue: hasQueue,
          activeItem: activeItem,
        ),
        Expanded(
          child: _buildBodyContent(
            context,
            watchState: watchState,
            activeItem: activeItem,
            bottomClearance: watchState.isBatchSelecting ? 16 : bottomClearance,
          ),
        ),
      ],
    );
  }

  Widget _buildTabletLayout(
    BuildContext context, {
    required WatchState watchState,
    required bool hasQueue,
    required SctvPlaybackItem? activeItem,
  }) {
    final extraColors = SctvExtraColors.of(context);
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;
    final activeOfflineTask = _resolveActiveOfflineTask(watchState, activeItem);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          key: const ValueKey<String>('watch-tablet-left'),
          flex: 5,
          child: Column(
            children: <Widget>[
              _buildStickyPlayerBox(
                context,
                watchState: watchState,
                hasQueue: hasQueue,
                activeItem: activeItem,
              ),
              Expanded(
                child: ListView(
                  physics: adaptiveScrollPhysics(context),
                  padding: EdgeInsets.fromLTRB(16, 14, 16, bottomClearance),
                  children: _buildMetadataWidgets(
                    context,
                    watchState: watchState,
                    activeItem: activeItem,
                    activeOfflineTask: activeOfflineTask,
                  ),
                ),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: extraColors.dividerHairline),
        Expanded(
          key: const ValueKey<String>('watch-tablet-right'),
          flex: 4,
          child: SafeArea(
            left: false,
            bottom: false,
            child: _buildArchiveOrQueuePane(
              context,
              watchState: watchState,
              activeItem: activeItem,
              activeOfflineTask: activeOfflineTask,
              bottomClearance: watchState.isBatchSelecting
                  ? 16
                  : bottomClearance,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBodyContent(
    BuildContext context, {
    required WatchState watchState,
    required SctvPlaybackItem? activeItem,
    required double bottomClearance,
  }) {
    final extraColors = SctvExtraColors.of(context);
    final activeOfflineTask = _resolveActiveOfflineTask(watchState, activeItem);

    if (watchState.isLoading) {
      return const _WatchBodySkeleton();
    }

    if (_hasFatalError(watchState)) {
      return _buildFatalErrorView(watchState);
    }

    if (watchState.isOfflineMode && activeOfflineTask != null) {
      return CustomScrollView(
        physics: adaptiveScrollPhysics(context),
        slivers: <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, bottomClearance),
            sliver: OfflineWatchBody(
              activeTask: activeOfflineTask,
              queue: watchState.offlineQueue,
              isTitleExpanded: _isTitleExpandedFor(activeOfflineTask.contentId),
              onToggleTitleExpanded: () =>
                  _toggleTitleExpandedFor(activeOfflineTask.contentId),
              onShare: (origin) => unawaited(
                _handleShareTap(
                  activeItem ??
                      SctvPlaybackItem.fromDownload(activeOfflineTask),
                  activeOfflineTask,
                  sharePositionOrigin: origin,
                ),
              ),
              onOpenOnline: activeOfflineTask.programmeId.trim().isNotEmpty
                  ? () => _openOnlineFromOffline(activeOfflineTask)
                  : null,
              onTapQueueIndex: (index) =>
                  unawaited(_playbackController.playIndex(index)),
            ),
          ),
        ],
      );
    }

    return CustomScrollView(
      physics: adaptiveScrollPhysics(context),
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            watchState.activeOfflineFallback == null ? 0 : bottomClearance,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ..._buildMetadataWidgets(
                  context,
                  watchState: watchState,
                  activeItem: activeItem,
                  activeOfflineTask: activeOfflineTask,
                ),
                if (watchState.dateIndex != null) ...<Widget>[
                  const SizedBox(height: 16),
                  Divider(height: 1, color: extraColors.dividerHairline),
                  const SizedBox(height: 14),
                  _buildDateNavigatorStrip(watchState),
                ],
              ],
            ),
          ),
        ),
        if (watchState.activeOfflineFallback == null)
          _buildEpisodesOrLoadingSliver(
            watchState: watchState,
            activeItem: activeItem,
            topPadding: 16,
            bottomClearance: bottomClearance,
          ),
      ],
    );
  }

  Widget _buildArchiveOrQueuePane(
    BuildContext context, {
    required WatchState watchState,
    required SctvPlaybackItem? activeItem,
    required DownloadTaskRecord? activeOfflineTask,
    required double bottomClearance,
  }) {
    if (watchState.isLoading) {
      return const _WatchBodySkeleton();
    }

    if (_hasFatalError(watchState)) {
      return _buildFatalErrorView(watchState);
    }

    if (watchState.isOfflineMode && activeOfflineTask != null) {
      return CustomScrollView(
        physics: adaptiveScrollPhysics(context),
        slivers: <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, bottomClearance),
            sliver: OfflineQueueListSection(
              queue: watchState.offlineQueue,
              activeContentId: activeOfflineTask.contentId,
              onTapIndex: (index) =>
                  unawaited(_playbackController.playIndex(index)),
            ),
          ),
        ],
      );
    }

    if (watchState.activeOfflineFallback != null) {
      return const Center(
        child: StateMessageView(
          icon: Icons.cloud_off_rounded,
          title: '离线播放中',
          message: '网络恢复后可浏览完整节目期数',
        ),
      );
    }

    return CustomScrollView(
      physics: adaptiveScrollPhysics(context),
      slivers: <Widget>[
        if (watchState.dateIndex != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            sliver: SliverToBoxAdapter(
              child: _buildDateNavigatorStrip(watchState),
            ),
          ),
        _buildEpisodesOrLoadingSliver(
          watchState: watchState,
          activeItem: activeItem,
          topPadding: watchState.dateIndex != null ? 0 : 14,
          bottomClearance: bottomClearance,
        ),
      ],
    );
  }

  Widget _buildDateNavigatorStrip(WatchState watchState) {
    return DateNavigatorStrip(
      dateIndex: watchState.dateIndex!,
      selectedDate: watchState.selectedDate,
      selectedEditionId: watchState.selectedEditionId,
      onSelectDate: (isoDate) => unawaited(
        ref.read(watchControllerProvider(_params).notifier).selectDate(isoDate),
      ),
      onSelectEdition: (editionId) => unawaited(
        ref
            .read(watchControllerProvider(_params).notifier)
            .selectEdition(editionId),
      ),
      onOpenCalendar: () => unawaited(_openCalendarSheet(watchState)),
    );
  }

  Widget _buildEpisodesOrLoadingSliver({
    required WatchState watchState,
    required SctvPlaybackItem? activeItem,
    required double topPadding,
    required double bottomClearance,
  }) {
    if (watchState.isLoadingEdition) {
      return SliverPadding(
        padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomClearance),
        sliver: const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator.adaptive()),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomClearance),
      sliver: EpisodesListSection(
        contents: watchState.contents,
        activeContentId: activeItem?.contentId,
        isBatchSelecting: watchState.isBatchSelecting,
        selectedBatchIds: watchState.selectedBatchContentIds,
        allPlayableSelected: watchState.allPlayableSelected,
        hasPlayableItems: watchState.playableContents.isNotEmpty,
        onTapEpisode: (index) => _onTapEpisodeRow(watchState, index),
        onLongPressPlayable: (contentId) =>
            _handleLongPressPlayable(watchState, contentId),
        onEnterBatchSelect: () => ref
            .read(watchControllerProvider(_params).notifier)
            .enterBatchSelect(),
        onExitBatchSelect: () => ref
            .read(watchControllerProvider(_params).notifier)
            .exitBatchSelect(),
        onToggleSelectAll: () => ref
            .read(watchControllerProvider(_params).notifier)
            .toggleSelectAllPlayable(),
      ),
    );
  }

  List<Widget> _buildMetadataWidgets(
    BuildContext context, {
    required WatchState watchState,
    required SctvPlaybackItem? activeItem,
    required DownloadTaskRecord? activeOfflineTask,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (watchState.isOfflineMode && activeOfflineTask != null) {
      return <Widget>[
        OfflineClipMetadataSection(
          task: activeOfflineTask,
          isExpanded: _isTitleExpandedFor(activeOfflineTask.contentId),
          onToggleExpanded: () =>
              _toggleTitleExpandedFor(activeOfflineTask.contentId),
          onShare: (origin) => unawaited(
            _handleShareTap(
              activeItem ?? SctvPlaybackItem.fromDownload(activeOfflineTask),
              activeOfflineTask,
              sharePositionOrigin: origin,
            ),
          ),
          onOpenOnline: activeOfflineTask.programmeId.trim().isNotEmpty
              ? () => _openOnlineFromOffline(activeOfflineTask)
              : null,
        ),
      ];
    }

    final widgets = <Widget>[];
    final notice =
        watchState.offlineFallbackNotice ?? watchState.dateFallbackNotice;
    if (notice != null) {
      widgets
        ..add(NoticeBanner(message: notice))
        ..add(const SizedBox(height: 12));
    }

    if (activeItem != null) {
      final metaParts = <String>[
        if (activeItem.programmeName.trim().isNotEmpty)
          activeItem.programmeName.trim(),
        if (activeItem.pubTime != null && activeItem.pubTime!.trim().isNotEmpty)
          activeItem.pubTime!.trim()
        else if (activeItem.broadcastDate != null &&
            activeItem.broadcastDate!.trim().isNotEmpty)
          activeItem.broadcastDate!.trim(),
      ];

      widgets.addAll(<Widget>[
        ExpandableWatchTitle(
          title: activeItem.title,
          isExpanded: _isTitleExpandedFor(activeItem.contentId),
          onToggleExpanded: () => _toggleTitleExpandedFor(activeItem.contentId),
        ),
        if (metaParts.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            metaParts.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 14),
        _WatchActionBarHost(
          activeItem: activeItem,
          offlineFallbackTask: watchState.activeOfflineFallback,
          onDownloadTap: (existingTask) =>
              unawaited(_handleDownloadTap(activeItem, existingTask)),
          onBookmarkTap: () => unawaited(_handleBookmarkTap(activeItem)),
          onShareTap: (origin, existingTask) => unawaited(
            _handleShareTap(
              activeItem,
              existingTask,
              sharePositionOrigin: origin,
            ),
          ),
        ),
      ]);
    } else if (watchState.programmeName.isNotEmpty) {
      widgets.add(
        Text(
          watchState.programmeName,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return widgets;
  }

  bool _hasFatalError(WatchState watchState) {
    return !watchState.isLoading &&
        watchState.errorMessage != null &&
        watchState.activeOfflineFallback == null &&
        watchState.contents.isEmpty &&
        watchState.offlineQueue.isEmpty;
  }

  Widget _buildFatalErrorView(WatchState watchState) {
    return StateMessageView(
      icon: Icons.error_outline_rounded,
      title: watchState.errorMessage!,
      actionLabel: '重试',
      onAction: () => unawaited(
        ref
            .read(watchControllerProvider(_params).notifier)
            .load(forceRefresh: true),
      ),
    );
  }

  /// Gates [SctvPlaybackState.currentItem] to items owned by the currently
  /// loaded edition or offline queue so prior routes cannot leak stale metadata.
  SctvPlaybackItem? _resolveActiveItem(
    WatchState watchState,
    SctvPlaybackItem? candidate,
  ) {
    if (watchState.isLoading || _hasFatalError(watchState)) {
      return null;
    }

    if (watchState.isOfflineMode) {
      if (candidate != null &&
          watchState.offlineQueue.any(
            (task) => task.contentId == candidate.contentId,
          )) {
        return candidate;
      }
      return null;
    }

    final offlineFallback = watchState.activeOfflineFallback;
    if (offlineFallback != null) {
      if (candidate != null &&
          candidate.contentId == offlineFallback.contentId) {
        return candidate;
      }
      return SctvPlaybackItem.fromDownload(offlineFallback);
    }

    if (watchState.isLoadingEdition) {
      // Keep the currently playing episode's header & action bar anchored while
      // the newly selected edition is still loading so the top block never jumps.
      if (candidate != null &&
          candidate.programmeId == watchState.programmeId &&
          watchState.contents.any((item) => item.id == candidate.contentId)) {
        return candidate;
      }
      return null;
    }

    if (candidate != null &&
        watchState.contents.any((item) => item.id == candidate.contentId) &&
        (watchState.selectedEditionId == null ||
            candidate.dateId == watchState.selectedEditionId)) {
      return candidate;
    }

    // Bridge the single-frame gap between updating `watchState.contents` and
    // `playbackController.loadQueue(...)` publishing the new edition's item.
    if (watchState.contents.isNotEmpty) {
      final fallbackContent = watchState.contents.firstWhere(
        (item) => item.playable,
        orElse: () => watchState.contents.first,
      );
      return SctvPlaybackItem.fromContent(
        programmeId: watchState.programmeId,
        programmeName: watchState.programmeName,
        dateId: watchState.selectedEditionId ?? '',
        broadcastDate: watchState.selectedDate,
        content: fallbackContent,
      );
    }
    return null;
  }

  DownloadTaskRecord? _resolveActiveOfflineTask(
    WatchState watchState,
    SctvPlaybackItem? activeItem,
  ) {
    if (!watchState.isOfflineMode) {
      return watchState.activeOfflineFallback;
    }
    if (watchState.offlineQueue.isEmpty) {
      return null;
    }
    if (activeItem != null) {
      for (final task in watchState.offlineQueue) {
        if (task.contentId == activeItem.contentId) {
          return task;
        }
      }
    }
    return watchState.offlineQueue.first;
  }

  void _onTapEpisodeRow(WatchState watchState, int index) {
    final content = watchState.contents[index];
    if (watchState.isBatchSelecting) {
      if (!content.playable) {
        showAdaptiveFeedback(context, message: '该条内容暂无可用视频');
        return;
      }
      ref
          .read(watchControllerProvider(_params).notifier)
          .toggleBatchItem(content.id);
      return;
    }

    if (!content.playable) {
      showAdaptiveFeedback(context, message: '该条内容暂无可用视频');
      return;
    }
    unawaited(_playbackController.playIndex(index));
  }
}

/// Scopes bookmark membership and active download progress subscriptions to
/// [WatchActionBar] alone so bookmark toggles and download byte ticks never
/// rebuild `WatchScreen` or the episode list.
class _WatchActionBarHost extends ConsumerWidget {
  const _WatchActionBarHost({
    required this.activeItem,
    required this.offlineFallbackTask,
    required this.onDownloadTap,
    required this.onBookmarkTap,
    required this.onShareTap,
  });

  final SctvPlaybackItem activeItem;
  final DownloadTaskRecord? offlineFallbackTask;
  final ValueChanged<DownloadTaskRecord?> onDownloadTap;
  final VoidCallback onBookmarkTap;
  final void Function(Rect? origin, DownloadTaskRecord? existingTask)
  onShareTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSaved = ref.watch(watchIsSavedProvider(activeItem.contentId));
    final downloadTask =
        ref.watch(watchDownloadTaskForContentProvider(activeItem.contentId)) ??
        offlineFallbackTask;

    return WatchActionBar(
      isSaved: isSaved,
      downloadTask: downloadTask,
      downloadEnabled: activeItem.playable,
      onDownloadTap: () => onDownloadTap(downloadTask),
      onBookmarkTap: onBookmarkTap,
      onShareTap: (origin) => onShareTap(origin, downloadTask),
    );
  }
}

class _WatchBodySkeleton extends StatelessWidget {
  const _WatchBodySkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: const <Widget>[
        ShimmerSkeleton(
          height: 20,
          borderRadius: BorderRadius.all(Radius.circular(6)),
        ),
        SizedBox(height: 8),
        ShimmerSkeleton(
          width: 220,
          height: 14,
          borderRadius: BorderRadius.all(Radius.circular(5)),
        ),
        SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: ShimmerSkeleton(
                height: 44,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: ShimmerSkeleton(
                height: 44,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: ShimmerSkeleton(
                height: 44,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          ],
        ),
        SizedBox(height: 20),
        ShimmerSkeleton(
          height: 34,
          borderRadius: BorderRadius.all(Radius.circular(17)),
        ),
        SizedBox(height: 20),
        ShimmerSkeleton(
          height: 68,
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        SizedBox(height: 12),
        ShimmerSkeleton(
          height: 68,
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
      ],
    );
  }
}
