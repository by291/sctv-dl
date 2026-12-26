import 'dart:async';

import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_audio_handler.dart';
import 'package:sctv_mobile/core/media/sctv_playback_state.dart';
import 'package:sctv_mobile/core/model/model.dart';

/// Shared in-memory [PreferencesRepository] fake backed by [InMemoryPreferencesStore].
class FakePreferencesRepository extends PreferencesRepository {
  FakePreferencesRepository([UserPreferences? initial])
    : super(
        InMemoryPreferencesStore(
          initial == null
              ? null
              : <String, Object>{
                  'sctv.theme_mode': initial.themeMode.name,
                  'sctv.use_dynamic_color': initial.useDynamicColor,
                  if (initial.pinnedProgrammeIds.isNotEmpty)
                    'sctv.pinned_programme_ids': initial.pinnedProgrammeIds,
                  'sctv.default_playback_speed': initial.defaultPlaybackSpeed,
                  'sctv.auto_play': initial.autoPlay,
                  'sctv.auto_play_next': initial.autoPlayNext,
                  'sctv.default_download_quality':
                      initial.defaultDownloadQuality.name,
                  'sctv.wifi_only_downloads': initial.wifiOnlyDownloads,
                },
        ),
      );
}

/// Shared in-memory [WatchHistoryRepository] fake for app and feature tests.
class FakeWatchHistoryRepository implements WatchHistoryRepository {
  FakeWatchHistoryRepository([List<WatchHistoryEntry>? initial])
    : _entries = ReplayValueStream<List<WatchHistoryEntry>>(
        List<WatchHistoryEntry>.unmodifiable(
          initial ?? const <WatchHistoryEntry>[],
        ),
      );

  final ReplayValueStream<List<WatchHistoryEntry>> _entries;
  final List<WatchHistoryEntry> upserted = <WatchHistoryEntry>[];
  final List<String> removedIds = <String>[];
  int clearAllCount = 0;

  List<WatchHistoryEntry> get current => _entries.current;

  void seed(List<WatchHistoryEntry> entries) {
    _entries.emit(List<WatchHistoryEntry>.unmodifiable(entries), force: true);
  }

  @override
  Stream<List<WatchHistoryEntry>> watchAll() => _entries.watch();

  @override
  Future<WatchHistoryEntry?> getByContentId(String contentId) async {
    for (final entry in _entries.current) {
      if (entry.contentId == contentId) {
        return entry;
      }
    }
    return null;
  }

  @override
  Future<void> upsert(WatchHistoryEntry entry) async {
    upserted.add(entry);
    final updated = _entries.current
        .where((e) => e.contentId != entry.contentId)
        .toList();
    updated.insert(0, entry);
    seed(updated);
  }

  @override
  Future<void> remove(String contentId) async {
    removedIds.add(contentId);
    seed(_entries.current.where((e) => e.contentId != contentId).toList());
  }

  @override
  Future<void> clearAll() async {
    clearAllCount++;
    seed(const <WatchHistoryEntry>[]);
  }

  Future<void> dispose() => _entries.close();
}

/// Shared in-memory [SavedVideoRepository] fake for app and feature tests.
class FakeSavedVideoRepository implements SavedVideoRepository {
  FakeSavedVideoRepository([List<SavedVideoEntry>? initial])
    : _entries = ReplayValueStream<List<SavedVideoEntry>>(
        List<SavedVideoEntry>.unmodifiable(
          initial ?? const <SavedVideoEntry>[],
        ),
      );

  final ReplayValueStream<List<SavedVideoEntry>> _entries;
  final List<SavedVideoEntry> savedEntries = <SavedVideoEntry>[];
  final List<String> removedIds = <String>[];
  int clearAllCount = 0;

  List<SavedVideoEntry> get current => _entries.current;

  void seed(List<SavedVideoEntry> entries) {
    _entries.emit(List<SavedVideoEntry>.unmodifiable(entries), force: true);
  }

  @override
  Stream<List<SavedVideoEntry>> watchAll() => _entries.watch();

  @override
  Stream<bool> watchIsSaved(String contentId) {
    return watchAll()
        .map((list) => list.any((entry) => entry.contentId == contentId))
        .distinct();
  }

  @override
  Future<bool> toggle(SavedVideoEntry entry) async {
    final exists = _entries.current.any((e) => e.contentId == entry.contentId);
    if (exists) {
      await remove(entry.contentId);
      return false;
    }
    await save(entry);
    return true;
  }

  @override
  Future<void> save(SavedVideoEntry entry) async {
    savedEntries.add(entry);
    final updated = _entries.current
        .where((e) => e.contentId != entry.contentId)
        .toList();
    updated.insert(0, entry);
    seed(updated);
  }

  @override
  Future<void> remove(String contentId) async {
    removedIds.add(contentId);
    seed(_entries.current.where((e) => e.contentId != contentId).toList());
  }

  @override
  Future<void> clearAll() async {
    clearAllCount++;
    seed(const <SavedVideoEntry>[]);
  }

  Future<void> dispose() => _entries.close();
}

/// Shared in-memory [DownloadRepository] fake for app and feature tests.
class FakeDownloadRepository implements DownloadRepository {
  FakeDownloadRepository([List<DownloadTaskRecord>? initial])
    : _tasks = ReplayValueStream<List<DownloadTaskRecord>>(
        List<DownloadTaskRecord>.unmodifiable(
          initial ?? const <DownloadTaskRecord>[],
        ),
      );

  final ReplayValueStream<List<DownloadTaskRecord>> _tasks;
  final Map<String, bool> fileExistsByContentId = <String, bool>{};
  final List<DownloadRequest> enqueuedRequests = <DownloadRequest>[];
  final List<List<DownloadRequest>> batchRequests = <List<DownloadRequest>>[];
  final List<String> pausedIds = <String>[];
  final List<String> resumedIds = <String>[];
  final List<String> retriedIds = <String>[];
  final List<String> canceledIds = <String>[];
  final List<({String contentId, bool deleteLocalFile})> deletedCalls =
      <({String contentId, bool deleteLocalFile})>[];
  int pauseAllCalls = 0;
  int resumeAllCalls = 0;
  int verifyCalls = 0;
  final Map<String, int> verifyCallsById = <String, int>{};
  Object? enqueueError;
  Future<bool> Function(DownloadTaskRecord task)? onVerifyLocalFileExists;

  List<DownloadTaskRecord> get current => _tasks.current;

  void seed(List<DownloadTaskRecord> tasks) {
    _tasks.emit(List<DownloadTaskRecord>.unmodifiable(tasks), force: true);
  }

  void seedCompleted(DownloadTaskRecord task) {
    final updated = _tasks.current
        .where((existing) => existing.contentId != task.contentId)
        .toList();
    updated.add(task);
    updated.sort((a, b) => b.updatedAtEpochMs.compareTo(a.updatedAtEpochMs));
    seed(updated);
  }

  @override
  Future<void> initialize() async {}

  @override
  Stream<List<DownloadTaskRecord>> watchAll() => _tasks.watch();

  @override
  Stream<int> watchActiveCount() => watchAll()
      .map(
        (list) => list
            .where(
              (t) =>
                  t.status == DownloadStatus.queued ||
                  t.status == DownloadStatus.downloading,
            )
            .length,
      )
      .distinct();

  @override
  Future<DownloadTaskRecord?> getCompletedByContentId(String contentId) async {
    for (final task in _tasks.current) {
      if (task.contentId == contentId &&
          task.status == DownloadStatus.completed) {
        return task;
      }
    }
    return null;
  }

  @override
  Future<bool> verifyLocalFileExists(DownloadTaskRecord task) async {
    verifyCalls++;
    verifyCallsById[task.contentId] =
        (verifyCallsById[task.contentId] ?? 0) + 1;
    if (onVerifyLocalFileExists != null) {
      return onVerifyLocalFileExists!(task);
    }
    return fileExistsByContentId[task.contentId] ?? true;
  }

  @override
  Future<void> enqueue(DownloadRequest request) =>
      enqueueBatch(<DownloadRequest>[request]);

  @override
  Future<void> enqueueBatch(List<DownloadRequest> requests) async {
    if (enqueueError != null) {
      throw enqueueError!;
    }
    batchRequests.add(List<DownloadRequest>.unmodifiable(requests));
    enqueuedRequests.addAll(requests);
  }

  @override
  Future<void> pause(String contentId) async {
    pausedIds.add(contentId);
  }

  @override
  Future<void> resume(String contentId) async {
    resumedIds.add(contentId);
  }

  @override
  Future<void> pauseAll() async {
    pauseAllCalls++;
  }

  @override
  Future<void> resumeAll() async {
    resumeAllCalls++;
  }

  @override
  Future<void> retry(String contentId) async {
    retriedIds.add(contentId);
  }

  @override
  Future<void> cancel(String contentId) async {
    canceledIds.add(contentId);
  }

  @override
  Future<void> delete(String contentId, {required bool deleteLocalFile}) async {
    deletedCalls.add((contentId: contentId, deleteLocalFile: deleteLocalFile));
    seed(_tasks.current.where((t) => t.contentId != contentId).toList());
  }

  @override
  Future<void> dispose() => _tasks.close();
}

/// Shared in-memory [ProgrammeRepository] fake for app and feature tests.
class FakeProgrammeRepository implements ProgrammeRepository {
  FakeProgrammeRepository({
    List<Programme> programmes = const <Programme>[],
    Map<String, List<BroadcastDate>>? datesByProgramme,
    Map<String, List<ProgrammeContent>>? contentsByKey,
    List<CachedEditionClip> cachedClips = const <CachedEditionClip>[],
  }) : _programmes = programmes,
       _datesByProgramme = datesByProgramme ?? <String, List<BroadcastDate>>{},
       _contentsByKey = contentsByKey ?? <String, List<ProgrammeContent>>{},
       _cachedClipsStream = ReplayValueStream<List<CachedEditionClip>>(
         List<CachedEditionClip>.unmodifiable(cachedClips),
       );

  List<Programme> _programmes;
  final Map<String, List<BroadcastDate>> _datesByProgramme;
  final Map<String, List<ProgrammeContent>> _contentsByKey;
  final Map<String, Completer<List<ProgrammeContent>>>
  pendingContentsByEdition = <String, Completer<List<ProgrammeContent>>>{};
  final ReplayValueStream<List<CachedEditionClip>> _cachedClipsStream;

  int getProgrammesCalls = 0;
  int forceRefreshCount = 0;
  int getDatesCalls = 0;
  int getContentsCalls = 0;
  int clearCacheCalls = 0;
  Object? programmesError;
  Object? failNextProgrammesError;
  Object? datesError;
  Object? contentsError;
  bool exposeCachedProgrammes = true;

  void seedProgrammes(List<Programme> programmes) {
    _programmes = programmes;
  }

  void seedCachedClips(List<CachedEditionClip> clips) {
    _cachedClipsStream.emit(
      List<CachedEditionClip>.unmodifiable(clips),
      force: true,
    );
  }

  @override
  List<Programme>? get cachedProgrammes =>
      exposeCachedProgrammes ? _programmes : null;

  @override
  List<CachedEditionClip> get currentCachedClips => _cachedClipsStream.current;

  @override
  Stream<List<CachedEditionClip>> watchCachedClips() =>
      _cachedClipsStream.watch();

  @override
  Future<List<Programme>> getProgrammes({bool forceRefresh = false}) async {
    getProgrammesCalls++;
    if (forceRefresh) {
      forceRefreshCount++;
    }
    final nextError = failNextProgrammesError;
    if (nextError != null) {
      failNextProgrammesError = null;
      throw nextError;
    }
    if (programmesError != null) {
      throw programmesError!;
    }
    return _programmes;
  }

  @override
  Future<List<BroadcastDate>> getDates(
    String programmeId, {
    bool forceRefresh = false,
  }) async {
    getDatesCalls++;
    if (datesError != null) {
      throw datesError!;
    }
    return _datesByProgramme[programmeId] ?? const <BroadcastDate>[];
  }

  @override
  Future<List<ProgrammeContent>> getContents(
    String programmeId,
    String dateId, {
    bool forceRefresh = false,
  }) async {
    getContentsCalls++;
    if (contentsError != null) {
      throw contentsError!;
    }
    final pending = pendingContentsByEdition[dateId];
    if (pending != null) {
      return pending.future;
    }
    return _contentsByKey['$programmeId:$dateId'] ??
        _contentsByKey[dateId] ??
        const <ProgrammeContent>[];
  }

  @override
  void clearCache() {
    clearCacheCalls++;
    seedCachedClips(const <CachedEditionClip>[]);
  }

  @override
  void dispose() {
    unawaited(_cachedClipsStream.close());
  }
}

/// Shared [SctvMediaSessionSink] test double.
class FakeMediaSessionSink implements SctvMediaSessionSink {
  int clearSessionCallCount = 0;
  int publishNowPlayingCallCount = 0;
  int publishStateCallCount = 0;
  Future<void> Function()? _onStop;

  Future<void> triggerStop() async => await _onStop?.call();

  @override
  void attachCallbacks({
    required Future<void> Function() onPlay,
    required Future<void> Function() onPause,
    required Future<void> Function(Duration position) onSeek,
    required Future<void> Function() onSkipToNext,
    required Future<void> Function() onSkipToPrevious,
    required Future<void> Function(double speed) onSetSpeed,
    required Future<void> Function() onStop,
  }) {
    _onStop = onStop;
  }

  @override
  void detachCallbacks() {
    _onStop = null;
  }

  @override
  Future<void> publishNowPlaying({
    required String contentId,
    required String title,
    required String programmeName,
    String? coverUrl,
    Duration? duration,
  }) async {
    publishNowPlayingCallCount++;
  }

  @override
  Future<void> publishPlaybackState({
    required bool playing,
    required SctvPlaybackStatus status,
    required Duration position,
    required Duration bufferedPosition,
    required double speed,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  }) async {
    publishStateCallCount++;
  }

  @override
  Future<void> clearSession() async {
    clearSessionCallCount++;
  }
}
