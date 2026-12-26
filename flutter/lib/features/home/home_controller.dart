import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';

part 'home_controller.freezed.dart';

/// Display-ready spotlight item rendered in Home's `最新播出` carousel.
@freezed
abstract class SpotlightEntry with _$SpotlightEntry {
  /// Creates an immutable [SpotlightEntry].
  const factory SpotlightEntry({
    /// Parent programme identifier (preserved as String for Snowflake IDs).
    required String programmeId,

    /// Parent programme display name.
    required String programmeName,

    /// Validated cover image URL (prefers latest clip artwork over programme cover).
    required String? coverUrl,

    /// Latest broadcast edition identifier, when hydrated.
    required String? dateId,

    /// Latest broadcast calendar date (`YYYY-MM-DD`), when hydrated.
    required String? broadcastDate,

    /// Latest playable clip identifier, when hydrated.
    required String? videoId,

    /// Headline shown on the spotlight card (latest clip title or programme name).
    required String headline,

    /// Whether the parent programme is currently pinned by the user.
    required bool isPinned,
  }) = _SpotlightEntry;
}

/// Immutable UI state managed by [HomeController].
@freezed
abstract class HomeState with _$HomeState {
  const HomeState._();

  /// Creates an immutable [HomeState].
  const factory HomeState({
    /// True while the initial catalogue request has not yet completed.
    @Default(true) bool isLoading,

    /// True while a pull-to-refresh or retry is executing over existing content.
    @Default(false) bool isRefreshing,

    /// Localized failure message shown only when no cached programmes exist.
    String? errorMessage,

    /// Raw programme catalogue returned by upstream.
    @Default(<Programme>[]) List<Programme> programmes,

    /// Ordered list of pinned programme identifiers from user preferences.
    @Default(<String>[]) List<String> pinnedProgrammeIds,

    /// Spotlight entries ordered pinned-first and supplemented up to 5 items.
    @Default(<SpotlightEntry>[]) List<SpotlightEntry> spotlightEntries,
  }) = _HomeState;

  /// Programmes sorted with pinned entries first (preserving exact pin order),
  /// followed by remaining catalogue entries in upstream order.
  List<Programme> get sortedProgrammes =>
      orderProgrammesWithPins(programmes, pinnedProgrammeIds);
}

/// Orders [programmes] with entries listed in [pinnedIds] placed first in their
/// exact pinned order, followed by remaining unique programmes in upstream order.
List<Programme> orderProgrammesWithPins(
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
final homeControllerProvider = NotifierProvider<HomeController, HomeState>(
  HomeController.new,
);

/// Orchestrates programme catalogue loading, spotlight edition hydration,
/// pull-to-refresh error isolation, and reactive pin ordering for Home.
class HomeController extends Notifier<HomeState> {
  /// Target number of cards shown in the `最新播出` spotlight carousel.
  ///
  /// Pinning a single programme always supplements with catalogue programmes up
  /// to this limit so the carousel never collapses to 1 card.
  static const int spotlightLimit = 5;

  final Map<String, _SpotlightDetail> _latestDetailsByProgrammeId =
      <String, _SpotlightDetail>{};
  int _loadGeneration = 0;

  @override
  HomeState build() {
    ref.listen<AsyncValue<UserPreferences>>(userPreferencesProvider, (
      previous,
      next,
    ) {
      final nextPinned = next.value?.pinnedProgrammeIds;
      if (nextPinned == null) {
        return;
      }
      _applyPinnedIds(nextPinned);
    });

    final initialPinned = _readPinnedIds();
    unawaited(Future<void>.microtask(() => _load(forceRefresh: false)));

    return HomeState(
      isLoading: true,
      pinnedProgrammeIds: List<String>.unmodifiable(initialPinned),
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
    return ref.read(preferencesRepositoryProvider).current.pinnedProgrammeIds;
  }

  void _applyPinnedIds(List<String> nextPinned) {
    if (!ref.mounted || listEquals(state.pinnedProgrammeIds, nextPinned)) {
      return;
    }

    final sorted = orderProgrammesWithPins(state.programmes, nextPinned);
    final spotlightTargets = sorted
        .take(spotlightLimit)
        .toList(growable: false);
    final spotlightEntries = _buildSpotlightEntries(
      targets: spotlightTargets,
      pinnedSet: nextPinned.toSet(),
    );

    state = state.copyWith(
      pinnedProgrammeIds: List<String>.unmodifiable(nextPinned),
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
      errorMessage: null,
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
      final sorted = orderProgrammesWithPins(programmes, pinnedIds);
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
        state = state.copyWith(isLoading: false, isRefreshing: false);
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
    final activeSorted = orderProgrammesWithPins(
      state.programmes,
      activePinned,
    );
    final activeTargets = activeSorted
        .take(spotlightLimit)
        .toList(growable: false);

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
          headline: (trimmedTitle != null && trimmedTitle.isNotEmpty)
              ? trimmedTitle
              : null,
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

  static String _describeError(Object error) {
    if (error is ProgrammeFailure) {
      return error.message;
    }
    return '节目加载失败，请稍后重试';
  }
}
