import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/search/quick_jump_engine.dart';

/// Pure-Dart Quick Jump ranking engine provider (owns one instance-scoped
/// [PinyinMatcher] LRU cache per container).
final searchEngineProvider = Provider<QuickJumpEngine>((ref) {
  return QuickJumpEngine();
});

/// Clock provider allowing deterministic relative-date (`今天`/`昨天`/`前天`) tests.
final searchClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// Reactive snapshot stream of already-cached broadcast clips (`最新播出`).
final searchCachedClipsProvider =
    StreamProvider.autoDispose<List<CachedEditionClip>>((ref) {
      return ref.watch(programmeRepositoryProvider).watchCachedClips();
    });

/// One-shot cached programme catalogue lookup for Search.
///
/// Reads `ProgrammeRepository.cachedProgrammes` synchronously when already warm,
/// or performs a single cache-backed fetch on screen entry so typing keystrokes
/// never trigger network requests.
final searchProgrammesProvider = FutureProvider.autoDispose<List<Programme>>((
  ref,
) async {
  final repo = ref.watch(programmeRepositoryProvider);
  final cached = repo.cachedProgrammes;
  if (cached != null) {
    return cached;
  }
  try {
    return await repo.getProgrammes();
  } catch (_) {
    // Keep bookmarks, history, and cached clips searchable even if offline.
    return const <Programme>[];
  }
});

/// Holds the active Quick Jump query string entered on `SearchScreen`.
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  /// Updates the active query string.
  void setQuery(String query) {
    if (state != query) {
      state = query;
    }
  }

  /// Clears the active query back to the zero-query state.
  void clear() => setQuery('');
}

/// Provider holding the current raw Quick Jump search query.
final searchQueryProvider =
    NotifierProvider.autoDispose<SearchQueryNotifier, String>(
      SearchQueryNotifier.new,
    );

/// Immutable state rendered by `SearchScreen`.
@immutable
final class SearchState {
  /// Raw query string currently typed or selected via quick date chips.
  final String query;

  /// True while reading cached programme metadata during initial open.
  final bool isLoadingProgrammes;

  /// Current ranked and deduplicated Quick Jump result groups.
  final QuickJumpResult result;

  /// Creates an immutable [SearchState].
  const SearchState({
    required this.query,
    required this.isLoadingProgrammes,
    required this.result,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchState &&
          other.query == query &&
          other.isLoadingProgrammes == isLoadingProgrammes &&
          other.result == result;

  @override
  int get hashCode => Object.hash(query, isLoadingProgrammes, result);
}

/// Declarative Quick Jump search state derived purely from canonical local
/// providers (`userPreferencesProvider`, `savedVideosListProvider`,
/// `watchHistoryListProvider`, `searchCachedClipsProvider`, and
/// `searchProgrammesProvider`).
final searchStateProvider = Provider.autoDispose<SearchState>((ref) {
  final query = ref.watch(searchQueryProvider);
  final engine = ref.watch(searchEngineProvider);
  final clock = ref.watch(searchClockProvider);

  final programmesAsync = ref.watch(searchProgrammesProvider);
  final syncCachedProgrammes = ref
      .read(programmeRepositoryProvider)
      .cachedProgrammes;
  final programmes =
      programmesAsync.value ?? syncCachedProgrammes ?? const <Programme>[];
  final isLoadingProgrammes =
      programmesAsync.isLoading && syncCachedProgrammes == null;

  final pinnedProgrammeIds =
      ref.watch(
        userPreferencesProvider.select(
          (async) => async.value?.pinnedProgrammeIds,
        ),
      ) ??
      ref.read(preferencesRepositoryProvider).current.pinnedProgrammeIds;

  final savedVideos =
      ref.watch(savedVideosListProvider).value ?? const <SavedVideoEntry>[];
  final watchHistory =
      ref.watch(watchHistoryListProvider).value ?? const <WatchHistoryEntry>[];
  final cachedClips =
      ref.watch(searchCachedClipsProvider).value ??
      ref.read(programmeRepositoryProvider).currentCachedClips;

  final result = engine.search(
    rawQuery: query,
    programmes: programmes,
    pinnedProgrammeIds: pinnedProgrammeIds,
    savedVideos: savedVideos,
    watchHistory: watchHistory,
    cachedClips: cachedClips,
    now: clock(),
  );

  return SearchState(
    query: query,
    isLoadingProgrammes: isLoadingProgrammes,
    result: result,
  );
});

/// Quick relative-date suggestion chips shown in Search's zero-query state.
const List<String> sctvQuickDateChips = <String>['今天', '昨天', '前天'];
