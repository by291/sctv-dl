import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';

import '../../app/providers.dart';

/// Reactive watch history stream feeding Home's `继续观看` shelf.
final homeWatchHistoryProvider =
    StreamProvider<List<WatchHistoryEntry>>((ref) {
  return ref.watch(watchHistoryRepositoryProvider).watchAll();
});

/// Display-ready spotlight item rendered in Home's `最新播出` carousel.
@immutable
final class SpotlightEntry {
  /// Parent programme identifier (preserved as String for Snowflake IDs).
  final String programmeId;

  /// Parent programme display name.
  final String programmeName;

  /// Validated cover image URL (prefers latest clip artwork over programme cover).
  final String? coverUrl;

  /// Latest broadcast edition identifier, when hydrated.
  final String? dateId;

  /// Latest broadcast calendar date (`YYYY-MM-DD`), when hydrated.
  final String? broadcastDate;

  /// Latest playable clip identifier, when hydrated.
  final String? videoId;

  /// Headline shown on the spotlight card (latest clip title or programme name).
  final String headline;

  /// Whether the parent programme is currently pinned by the user.
  final bool isPinned;

  /// Creates an immutable [SpotlightEntry].
  const SpotlightEntry({
    required this.programmeId,
    required this.programmeName,
    required this.coverUrl,
    required this.dateId,
    required this.broadcastDate,
    required this.videoId,
    required this.headline,
    required this.isPinned,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpotlightEntry &&
          other.programmeId == programmeId &&
          other.programmeName == programmeName &&
          other.coverUrl == coverUrl &&
          other.dateId == dateId &&
          other.broadcastDate == broadcastDate &&
          other.videoId == videoId &&
          other.headline == headline &&
          other.isPinned == isPinned;

  @override
  int get hashCode => Object.hash(
        programmeId,
        programmeName,
        coverUrl,
        dateId,
        broadcastDate,
        videoId,
        headline,
        isPinned,
      );
}

/// Immutable UI state managed by [HomeController].
@immutable
final class HomeState {
  /// True while the initial catalogue request has not yet completed.
  final bool isLoading;

  /// True while a pull-to-refresh or retry is executing over existing content.
  final bool isRefreshing;

  /// Localized failure message shown only when no cached programmes are available.
  final String? errorMessage;

  /// Raw programme catalogue returned by upstream.
  final List<Programme> programmes;

  /// Ordered list of pinned programme identifiers from user preferences.
  final List<String> pinnedProgrammeIds;

  /// Spotlight entries ordered pinned-first and supplemented up to 5 items.
  final List<SpotlightEntry> spotlightEntries;

  /// Programmes sorted with pinned entries first (preserving pin order),
  /// followed by remaining catalogue entries in upstream order.
  final List<Programme> sortedProgrammes;

  /// Creates an immutable [HomeState].
  const HomeState({
    this.isLoading = true,
    this.isRefreshing = false,
    this.errorMessage,
    this.programmes = const <Programme>[],
    this.pinnedProgrammeIds = const <String>[],
    this.spotlightEntries = const <SpotlightEntry>[],
    this.sortedProgrammes = const <Programme>[],
  });

  /// Returns a copy with specified fields updated.
  HomeState copyWith({
    bool? isLoading,
    bool? isRefreshing,
    String? errorMessage,
    bool clearError = false,
    List<Programme>? programmes,
    List<String>? pinnedProgrammeIds,
    List<SpotlightEntry>? spotlightEntries,
    List<Programme>? sortedProgrammes,
  }) {
    return HomeState(
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      programmes: programmes ?? this.programmes,
      pinnedProgrammeIds: pinnedProgrammeIds ?? this.pinnedProgrammeIds,
      spotlightEntries: spotlightEntries ?? this.spotlightEntries,
      sortedProgrammes: sortedProgrammes ?? this.sortedProgrammes,
    );
  }
}

final class _SpotlightDetail {
  final String dateId;
  final String broadcastDate;
  final String? videoId;
  final String? coverUrl;
  final String? headline;

  const _SpotlightDetail({
    required this.dateId,
    required this.broadcastDate,
    required this.videoId,
    required this.coverUrl,
    required this.headline,
  });
}

/// Provider exposing the Home discovery state and actions.
final homeControllerProvider =
    NotifierProvider<HomeController, HomeState>(HomeController.new);

/// Orchestrates programme catalogue loading, spotlight edition hydration,
/// pull-to-refresh error isolation, and reactive pin ordering for Home.
class HomeController extends Notifier<HomeState> {
  /// Target number of cards shown in the `最新播出` spotlight carousel.
  ///
  /// Pinning a single programme always supplements with flagship/catalogue
  /// programmes up to this limit so the carousel never collapses to 1 card.
  static const int spotlightLimit = 5;

  final Map<String, _SpotlightDetail> _latestDetailsByProgrammeId =
      <String, _SpotlightDetail>{};
  int _loadGeneration = 0;

  @override
  HomeState build() {
    ref.listen<AsyncValue<UserPreferences>>(
      userPreferencesProvider,
      (previous, next) {
        final nextPinned = next.value?.pinnedProgrammeIds;
        if (nextPinned == null) {
          return;
        }
        _applyPinnedIds(nextPinned);
      },
    );

    final initialPinned = _readPinnedIds();
    Future.microtask(() => _load(forceRefresh: false));

    return HomeState(
      isLoading: true,
      pinnedProgrammeIds: initialPinned,
    );
  }

  /// Refreshes the programme catalogue and latest spotlight editions.
  ///
  /// When existing programmes are already visible, failures leave the list
  /// intact and return a localized message for transient feedback.
  Future<String?> refresh() => _load(forceRefresh: true);

  /// Toggles pin membership for [programmeId].
  ///
  /// Returns `true` if the programme is now pinned, or `false` if unpinned.
  Future<bool> togglePin(String programmeId) async {
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    await prefsRepo.togglePin(programmeId);
    if (!ref.mounted) {
      return false;
    }
    return prefsRepo.current.pinnedProgrammeIds.contains(programmeId);
  }

  List<String> _readPinnedIds() {
    final prefsAsync = ref.read(userPreferencesProvider);
    if (prefsAsync.hasValue) {
      return prefsAsync.requireValue.pinnedProgrammeIds;
    }
    return const <String>[];
  }

  void _applyPinnedIds(List<String> nextPinned) {
    if (!ref.mounted || listEquals(state.pinnedProgrammeIds, nextPinned)) {
      return;
    }

    final sorted = _orderProgrammesWithPins(state.programmes, nextPinned);
    final spotlightTargets = sorted.take(spotlightLimit).toList(growable: false);
    final spotlightEntries = _buildSpotlightEntries(
      targets: spotlightTargets,
      pinnedSet: nextPinned.toSet(),
    );

    state = state.copyWith(
      pinnedProgrammeIds: List<String>.unmodifiable(nextPinned),
      sortedProgrammes: sorted,
      spotlightEntries: spotlightEntries,
    );

    final missingTargets = spotlightTargets
        .where((p) => !_latestDetailsByProgrammeId.containsKey(p.id))
        .toList(growable: false);
    if (missingTargets.isNotEmpty) {
      unawaited(
        _hydrateSpotlights(
          targets: missingTargets,
          generation: _loadGeneration,
          forceRefresh: false,
        ),
      );
    }
  }

  Future<String?> _load({required bool forceRefresh}) async {
    if (!ref.mounted) {
      return null;
    }

    final generation = ++_loadGeneration;
    final hasExisting = state.programmes.isNotEmpty;
    state = state.copyWith(
      isLoading: !hasExisting,
      isRefreshing: hasExisting && forceRefresh,
      clearError: true,
    );

    try {
      final repo = ref.read(programmeRepositoryProvider);
      final programmes = await repo.getProgrammes(forceRefresh: forceRefresh);
      if (!ref.mounted || generation != _loadGeneration) {
        return null;
      }

      if (forceRefresh) {
        _latestDetailsByProgrammeId.clear();
      }

      // Re-read pinned IDs after awaiting in case preferences arrived or changed,
      // trusting an explicitly empty list once userPreferencesProvider has emitted.
      final prefsAsync = ref.read(userPreferencesProvider);
      final pinnedIds = prefsAsync.hasValue
          ? prefsAsync.requireValue.pinnedProgrammeIds
          : state.pinnedProgrammeIds;
      final sorted = _orderProgrammesWithPins(programmes, pinnedIds);
      final targets = sorted.take(spotlightLimit).toList(growable: false);
      final initialSpotlights = _buildSpotlightEntries(
        targets: targets,
        pinnedSet: pinnedIds.toSet(),
      );

      state = HomeState(
        isLoading: false,
        isRefreshing: forceRefresh,
        programmes: List<Programme>.unmodifiable(programmes),
        pinnedProgrammeIds: List<String>.unmodifiable(pinnedIds),
        sortedProgrammes: sorted,
        spotlightEntries: initialSpotlights,
      );

      await _hydrateSpotlights(
        targets: targets,
        generation: generation,
        forceRefresh: forceRefresh,
      );

      if (ref.mounted && generation == _loadGeneration) {
        state = state.copyWith(isRefreshing: false);
      }
      return null;
    } catch (error) {
      if (!ref.mounted || generation != _loadGeneration) {
        return null;
      }

      final message = _describeError(error);
      if (state.programmes.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          errorMessage: message,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
        );
      }
      return message;
    }
  }

  Future<void> _hydrateSpotlights({
    required List<Programme> targets,
    required int generation,
    required bool forceRefresh,
  }) async {
    if (targets.isEmpty) {
      return;
    }

    final repo = ref.read(programmeRepositoryProvider);
    final results = await Future.wait<MapEntry<String, _SpotlightDetail>?>(
      targets.map(
        (programme) => _fetchSpotlightDetail(
          repo: repo,
          programmeId: programme.id,
          forceRefresh: forceRefresh,
        ),
      ),
    );

    if (!ref.mounted || generation != _loadGeneration) {
      return;
    }

    var changed = false;
    for (final entry in results) {
      if (entry != null) {
        _latestDetailsByProgrammeId[entry.key] = entry.value;
        changed = true;
      }
    }

    if (!changed) {
      return;
    }

    final activePinned = state.pinnedProgrammeIds;
    final activeSorted = _orderProgrammesWithPins(state.programmes, activePinned);
    final activeTargets =
        activeSorted.take(spotlightLimit).toList(growable: false);

    state = state.copyWith(
      spotlightEntries: _buildSpotlightEntries(
        targets: activeTargets,
        pinnedSet: activePinned.toSet(),
      ),
    );
  }

  Future<MapEntry<String, _SpotlightDetail>?> _fetchSpotlightDetail({
    required ProgrammeRepository repo,
    required String programmeId,
    required bool forceRefresh,
  }) async {
    try {
      final dates = await repo.getDates(
        programmeId,
        forceRefresh: forceRefresh,
      );
      if (dates.isEmpty) {
        return null;
      }

      final latestDate = dates.first;
      final contents = await repo.getContents(
        programmeId,
        latestDate.id,
        forceRefresh: forceRefresh,
      );

      ProgrammeContent? leadClip;
      for (final item in contents) {
        if (item.playable) {
          leadClip = item;
          break;
        }
      }
      leadClip ??= contents.isNotEmpty ? contents.first : null;

      final trimmedTitle = leadClip?.title.trim();
      return MapEntry<String, _SpotlightDetail>(
        programmeId,
        _SpotlightDetail(
          dateId: latestDate.id,
          broadcastDate: latestDate.date,
          videoId: leadClip?.id,
          coverUrl: leadClip?.coverUrl,
          headline:
              (trimmedTitle != null && trimmedTitle.isNotEmpty) ? trimmedTitle : null,
        ),
      );
    } catch (_) {
      // Isolate individual spotlight edition failures so the carousel and grid
      // still render cleanly from the programme catalogue.
      return null;
    }
  }

  List<SpotlightEntry> _buildSpotlightEntries({
    required List<Programme> targets,
    required Set<String> pinnedSet,
  }) {
    return List<SpotlightEntry>.unmodifiable(
      targets.map((programme) {
        final detail = _latestDetailsByProgrammeId[programme.id];
        return SpotlightEntry(
          programmeId: programme.id,
          programmeName: programme.name,
          coverUrl: detail?.coverUrl ?? programme.coverUrl,
          dateId: detail?.dateId,
          broadcastDate: detail?.broadcastDate,
          videoId: detail?.videoId,
          headline: detail?.headline ?? programme.name,
          isPinned: pinnedSet.contains(programme.id),
        );
      }),
    );
  }

  static List<Programme> _orderProgrammesWithPins(
    List<Programme> programmes,
    List<String> pinnedIds,
  ) {
    if (programmes.isEmpty) {
      return const <Programme>[];
    }

    final byId = <String, Programme>{};
    for (final programme in programmes) {
      byId.putIfAbsent(programme.id, () => programme);
    }

    final placedIds = <String>{};
    final ordered = <Programme>[];

    for (final pinnedId in pinnedIds) {
      final programme = byId[pinnedId];
      if (programme != null && placedIds.add(programme.id)) {
        ordered.add(programme);
      }
    }

    for (final programme in programmes) {
      if (placedIds.add(programme.id)) {
        ordered.add(programme);
      }
    }

    return List<Programme>.unmodifiable(ordered);
  }

  static String _describeError(Object error) {
    if (error is ProgrammeFailure) {
      return error.message;
    }
    return '节目加载失败，请稍后重试';
  }
}
