import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_audio_handler.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Persistent Drift SQLite database backing watch history, bookmarks, and downloads.
final sctvDatabaseProvider = Provider<SctvDatabase>((ref) {
  final database = SctvDatabase.open();
  ref.onDispose(() {
    unawaited(database.close());
  });
  return database;
});

/// Direct-connect upstream metadata data source with hardened Dio settings.
///
/// Redirects are strictly disabled, response bodies are capped at 2 MiB, and
/// `Referer` is attached exclusively to trusted SCTV hosts.
final upstreamProgrammeDataSourceProvider =
    Provider<UpstreamProgrammeDataSource>((ref) {
      final dio = createSctvDio();
      ref.onDispose(dio.close);
      return UpstreamProgrammeDataSource(dio);
    });

/// Programme catalogue, dates, and edition repository with singleflight TTL cache.
final programmeRepositoryProvider = Provider<ProgrammeRepository>((ref) {
  final dataSource = ref.watch(upstreamProgrammeDataSourceProvider);
  final repository = ProgrammeRepository(dataSource);
  ref.onDispose(repository.dispose);
  return repository;
});

/// Watch history repository backed by [sctvDatabaseProvider] (100-entry cap).
final watchHistoryRepositoryProvider = Provider<WatchHistoryRepository>((ref) {
  final database = ref.watch(sctvDatabaseProvider);
  return WatchHistoryRepository(database);
});

/// Single-video bookmarks repository backed by [sctvDatabaseProvider] (500-entry cap).
final savedVideoRepositoryProvider = Provider<SavedVideoRepository>((ref) {
  final database = ref.watch(sctvDatabaseProvider);
  return SavedVideoRepository(database);
});

/// Persistent user preferences repository injected during app bootstrap or tests.
///
/// Must be overridden in the root [ProviderScope] / [ProviderContainer].
final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  throw UnimplementedError(
    'preferencesRepositoryProvider must be overridden during app bootstrap.',
  );
});

/// Platform download adapter wrapping `background_downloader` and OS exports.
final downloadEngineAdapterProvider = Provider<DownloadEngineAdapter>((ref) {
  return BackgroundDownloaderAdapter();
});

/// Queue coordinator enforcing max-2 concurrency, trusted-host headers, and persistence.
final downloadManagerProvider = Provider<SctvDownloadManager>((ref) {
  final database = ref.watch(sctvDatabaseProvider);
  final preferencesRepository = ref.watch(preferencesRepositoryProvider);
  final engine = ref.watch(downloadEngineAdapterProvider);
  return SctvDownloadManager(
    database: database,
    preferencesRepository: preferencesRepository,
    engine: engine,
  );
});

/// Offline download repository exposing reactive tasks and queue commands.
final downloadRepositoryProvider = Provider<DownloadRepository>((ref) {
  final manager = ref.watch(downloadManagerProvider);
  final repository = DownloadRepository(manager: manager);
  ref.onDispose(() {
    unawaited(repository.dispose());
  });
  return repository;
});

/// Shared verified local-file availability store across Watch and Downloads.
final localFileAvailabilityStoreProvider = Provider<LocalFileAvailabilityStore>(
  (ref) {
    final downloadRepository = ref.watch(downloadRepositoryProvider);
    final store = LocalFileAvailabilityStore(downloadRepository);
    ref.onDispose(() {
      unawaited(store.dispose());
    });
    return store;
  },
);

/// Canonical single-subscription stream of all watch history records shared
/// across Home, History, Bookmarks, Watch, and Quick Jump Search.
final watchHistoryListProvider = StreamProvider<List<WatchHistoryEntry>>((ref) {
  return ref.watch(watchHistoryRepositoryProvider).watchAll();
});

/// Canonical single-subscription stream of all bookmarked videos shared across
/// Bookmarks, Watch, and Quick Jump Search.
final savedVideosListProvider = StreamProvider<List<SavedVideoEntry>>((ref) {
  return ref.watch(savedVideoRepositoryProvider).watchAll();
});

/// Canonical single-subscription stream of all download tasks shared across
/// Downloads, Watch, and the shell navigation badge.
final downloadTasksListProvider = StreamProvider<List<DownloadTaskRecord>>((
  ref,
) {
  return ref.watch(downloadRepositoryProvider).watchAll();
});

/// Reactive stream of persisted [UserPreferences] consumed by theme, player, and Settings.
final userPreferencesProvider = StreamProvider<UserPreferences>((ref) {
  return ref.watch(preferencesRepositoryProvider).watch();
});

/// Reactive count of active (`queued + downloading`) offline download tasks
/// derived directly from [downloadTasksListProvider] without a second DB stream.
final activeDownloadCountProvider = Provider<int>((ref) {
  final tasks =
      ref.watch(downloadTasksListProvider).value ??
      const <DownloadTaskRecord>[];
  var activeCount = 0;
  for (final task in tasks) {
    if (task.status == DownloadStatus.queued ||
        task.status == DownloadStatus.downloading) {
      activeCount++;
    }
  }
  return activeCount;
});

/// Shared Dio-backed disk cache manager for SCTV cover artwork.
final imageCacheManagerProvider = Provider<SctvImageCacheManager>((ref) {
  return SctvImageCacheManager.instance;
});

/// Singleton OS media session bridge (`SctvAudioHandler`) injected at app bootstrap.
///
/// Defaults to `null` in unit and widget tests that do not initialize `audio_service`.
final sctvMediaSessionSinkProvider = Provider<SctvMediaSessionSink?>((ref) {
  return null;
});
