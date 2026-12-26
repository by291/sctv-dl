import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/search/pinyin_matcher.dart';
import 'package:sctv_mobile/features/search/quick_jump_engine.dart';

import '../../app/providers.dart';

/// Pure-Dart Quick Jump ranking engine provider.
final searchEngineProvider = Provider<QuickJumpEngine>((ref) {
  return const QuickJumpEngine();
});

/// Clock provider allowing deterministic relative-date (`今天`/`昨天`/`前天`) tests.
final searchClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// Reactive watch history stream consumed exclusively by Search.
final searchWatchHistoryProvider =
    StreamProvider.autoDispose<List<WatchHistoryEntry>>((ref) {
  return ref.watch(watchHistoryRepositoryProvider).watchAll();
});

/// Reactive bookmarks stream consumed exclusively by Search.
final searchSavedVideosProvider =
    StreamProvider.autoDispose<List<SavedVideoEntry>>((ref) {
  return ref.watch(savedVideoRepositoryProvider).watchAll();
});

/// Reactive snapshot stream of already-cached broadcast clips (`最新播出`).
final searchCachedClipsProvider =
    StreamProvider.autoDispose<List<CachedEditionClip>>((ref) {
  return ref.watch(programmeRepositoryProvider).watchCachedClips();
});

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

  /// Returns a copy with specified fields updated.
  SearchState copyWith({
    String? query,
    bool? isLoadingProgrammes,
    QuickJumpResult? result,
  }) {
    return SearchState(
      query: query ?? this.query,
      isLoadingProgrammes: isLoadingProgrammes ?? this.isLoadingProgrammes,
      result: result ?? this.result,
    );
  }
}

/// Provider exposing the auto-disposed Quick Jump search controller.
final searchControllerProvider =
    NotifierProvider.autoDispose<QuickJumpSearchController, SearchState>(
  QuickJumpSearchController.new,
);

/// Performs zero-network local Quick Jump filtering across date intents,
/// programmes, bookmarks, watch history, and already-cached broadcast clips.
class QuickJumpSearchController extends Notifier<SearchState> {
  /// Quick relative-date suggestion chips shown in the zero-query state.
  static const List<String> quickDateChips = <String>['今天', '昨天', '前天'];

  List<Programme> _programmes = const <Programme>[];
  List<String> _pinnedProgrammeIds = const <String>[];
  List<SavedVideoEntry> _savedVideos = const <SavedVideoEntry>[];
  List<WatchHistoryEntry> _watchHistory = const <WatchHistoryEntry>[];
  List<CachedEditionClip> _cachedClips = const <CachedEditionClip>[];
  String _query = '';

  @override
  SearchState build() {
    _pinnedProgrammeIds =
        ref.read(userPreferencesProvider).value?.pinnedProgrammeIds ??
            const <String>[];
    _savedVideos =
        ref.read(searchSavedVideosProvider).value ?? const <SavedVideoEntry>[];
    _watchHistory = ref.read(searchWatchHistoryProvider).value ??
        const <WatchHistoryEntry>[];
    _cachedClips = ref.read(programmeRepositoryProvider).currentCachedClips;

    ref.listen<AsyncValue<UserPreferences>>(
      userPreferencesProvider,
      (_, next) {
        final nextPinned = next.value?.pinnedProgrammeIds;
        if (nextPinned != null && !listEquals(_pinnedProgrammeIds, nextPinned)) {
          _pinnedProgrammeIds = nextPinned;
          _recompute();
        }
      },
    );

    ref.listen<AsyncValue<List<SavedVideoEntry>>>(
      searchSavedVideosProvider,
      (_, next) {
        final nextSaved = next.value;
        if (nextSaved != null && !listEquals(_savedVideos, nextSaved)) {
          _savedVideos = nextSaved;
          _recompute();
        }
      },
    );

    ref.listen<AsyncValue<List<WatchHistoryEntry>>>(
      searchWatchHistoryProvider,
      (_, next) {
        final nextHistory = next.value;
        if (nextHistory != null && !listEquals(_watchHistory, nextHistory)) {
          _watchHistory = nextHistory;
          _recompute();
        }
      },
    );

    ref.listen<AsyncValue<List<CachedEditionClip>>>(
      searchCachedClipsProvider,
      (_, next) {
        final nextClips = next.value;
        if (nextClips != null && !listEquals(_cachedClips, nextClips)) {
          _cachedClips = nextClips;
          _recompute();
        }
      },
    );

    // Hydrate programmes once on screen entry from ProgrammeRepository's TTL
    // cache; keystrokes and quick-date taps never touch the repository or network.
    Future.microtask(() => unawaited(_loadProgrammesFromCache()));

    return SearchState(
      query: _query,
      isLoadingProgrammes: true,
      result: _runEngine(),
    );
  }

  /// Updates the active query and filters local datasets immediately.
  void setQuery(String query) {
    if (_query == query) {
      return;
    }
    _query = query;
    _recompute();
  }

  /// Clears the active query and restores the zero-query suggestions.
  void clearQuery() => setQuery('');

  Future<void> _loadProgrammesFromCache() async {
    if (!ref.mounted) {
      return;
    }

    try {
      final programmes = await ref.read(programmeRepositoryProvider).getProgrammes();
      if (!ref.mounted) {
        return;
      }
      _programmes = programmes;
      state = state.copyWith(
        isLoadingProgrammes: false,
        result: _runEngine(),
      );
    } catch (_) {
      if (!ref.mounted) {
        return;
      }
      // Keep local bookmarks, watch history, and cached clips searchable even
      // when the programme catalogue is temporarily unavailable.
      state = state.copyWith(isLoadingProgrammes: false);
    }
  }

  void _recompute() {
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      query: _query,
      result: _runEngine(),
    );
  }

  QuickJumpResult _runEngine() {
    final engine = ref.read(searchEngineProvider);
    final clock = ref.read(searchClockProvider);
    return engine.search(
      rawQuery: _query,
      programmes: _programmes,
      pinnedProgrammeIds: _pinnedProgrammeIds,
      savedVideos: _savedVideos,
      watchHistory: _watchHistory,
      cachedClips: _cachedClips,
      now: clock(),
    );
  }
}
