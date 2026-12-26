import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';

final class _FakeUpstreamDataSource extends UpstreamProgrammeDataSource {
  _FakeUpstreamDataSource() : super(Dio());

  int fetchProgrammesCalls = 0;
  int fetchDatesCalls = 0;
  int fetchContentsCalls = 0;
  final List<String> requestedDateIds = <String>[];

  Future<List<Programme>> Function()? onFetchProgrammes;
  Future<List<BroadcastDate>> Function(String programmeId)? onFetchDates;
  Future<List<ProgrammeContent>> Function(String programmeId, String dateId)?
  onFetchContents;

  @override
  Future<List<Programme>> fetchProgrammes() {
    fetchProgrammesCalls++;
    final handler = onFetchProgrammes;
    if (handler != null) {
      return handler();
    }
    return Future<List<Programme>>.value(const <Programme>[
      Programme(
        id: '1916834567890123456',
        name: '四川新闻联播',
        coverUrl: 'https://kscgc.scgchc.com/sctv/xwlb.jpg',
      ),
    ]);
  }

  @override
  Future<List<BroadcastDate>> fetchDates(String programmeId) {
    fetchDatesCalls++;
    final handler = onFetchDates;
    if (handler != null) {
      return handler(programmeId);
    }
    return Future<List<BroadcastDate>>.value(<BroadcastDate>[
      BroadcastDate(id: 'd-$programmeId', date: '2026-12-25'),
    ]);
  }

  @override
  Future<List<ProgrammeContent>> fetchContents(
    String programmeId,
    String dateId,
  ) {
    fetchContentsCalls++;
    requestedDateIds.add('$programmeId:$dateId');
    final handler = onFetchContents;
    if (handler != null) {
      return handler(programmeId, dateId);
    }
    return Future<List<ProgrammeContent>>.value(<ProgrammeContent>[
      ProgrammeContent(
        id: 'c-$programmeId-$dateId',
        title: 'Clip $dateId',
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/$dateId.mp4',
        standardVideoUrl: null,
        pubTime: '2026-12-25 18:30:00',
        playable: true,
      ),
    ]);
  }
}

void main() {
  group('ProgrammeRepository', () {
    test(
      'enforces 5m/2m/1m TTL cache hits and expires strictly at deadline',
      () async {
        var now = 1_000_000;
        final upstream = _FakeUpstreamDataSource();
        final repository = ProgrammeRepository(upstream, nowMs: () => now);

        // Programmes: 5 minute TTL.
        await repository.getProgrammes();
        now += const Duration(minutes: 5).inMilliseconds - 1;
        await repository.getProgrammes();
        expect(upstream.fetchProgrammesCalls, 1);

        now += 1;
        await repository.getProgrammes();
        expect(upstream.fetchProgrammesCalls, 2);

        // Dates: 2 minute TTL.
        await repository.getDates('p1');
        now += const Duration(minutes: 2).inMilliseconds - 1;
        await repository.getDates('p1');
        expect(upstream.fetchDatesCalls, 1);

        now += 1;
        await repository.getDates('p1');
        expect(upstream.fetchDatesCalls, 2);

        // Contents: 1 minute TTL.
        await repository.getContents('p1', 'd1');
        now += const Duration(minutes: 1).inMilliseconds - 1;
        await repository.getContents('p1', 'd1');
        expect(upstream.fetchContentsCalls, 1);

        now += 1;
        await repository.getContents('p1', 'd1');
        expect(upstream.fetchContentsCalls, 2);
      },
    );

    test(
      'forceRefresh bypasses unexpired cache and prevents stale overwrite',
      () async {
        final firstCompleter = Completer<List<Programme>>();
        final secondCompleter = Completer<List<Programme>>();
        var call = 0;

        final upstream = _FakeUpstreamDataSource()
          ..onFetchProgrammes = () {
            call++;
            return call == 1 ? firstCompleter.future : secondCompleter.future;
          };
        final repository = ProgrammeRepository(upstream, nowMs: () => 0);

        final firstFuture = repository.getProgrammes();
        final refreshFuture = repository.getProgrammes(forceRefresh: true);

        expect(upstream.fetchProgrammesCalls, 2);

        const fresh = <Programme>[
          Programme(id: 'fresh', name: '最新节目', coverUrl: null),
        ];
        const stale = <Programme>[
          Programme(id: 'stale', name: '过期节目', coverUrl: null),
        ];

        secondCompleter.complete(fresh);
        expect(await refreshFuture, fresh);

        firstCompleter.complete(stale);
        expect(await firstFuture, stale);

        // Subsequent cache hit must serve the newer refresh result, not the late stale one.
        expect(await repository.getProgrammes(), fresh);
        expect(upstream.fetchProgrammesCalls, 2);
      },
    );

    test(
      'coalesces concurrent singleflight requests and never caches failures',
      () async {
        final programmesCompleter = Completer<List<Programme>>();
        final datesCompleter = Completer<List<BroadcastDate>>();
        final contentsCompleter = Completer<List<ProgrammeContent>>();
        var failContents = true;

        final upstream = _FakeUpstreamDataSource();
        upstream.onFetchProgrammes = () => programmesCompleter.future;
        upstream.onFetchDates = (_) => datesCompleter.future;
        upstream.onFetchContents = (programmeId, dateId) {
          if (failContents) {
            return contentsCompleter.future;
          }
          return Future<List<ProgrammeContent>>.value(<ProgrammeContent>[
            ProgrammeContent(
              id: 'recovered',
              title: '恢复成功',
              coverUrl: null,
              videoUrl: 'https://fscgc.scgchc.com/ok.mp4',
              standardVideoUrl: null,
              pubTime: null,
              playable: true,
            ),
          ]);
        };
        final repository = ProgrammeRepository(upstream, nowMs: () => 0);

        final p1 = repository.getProgrammes();
        final p2 = repository.getProgrammes();
        expect(upstream.fetchProgrammesCalls, 1);

        programmesCompleter.complete(const <Programme>[
          Programme(id: 'p1', name: '四川新闻联播', coverUrl: null),
        ]);
        expect(await p1, await p2);

        final d1 = repository.getDates('p1');
        final d2 = repository.getDates('p1');
        expect(upstream.fetchDatesCalls, 1);
        datesCompleter.complete(const <BroadcastDate>[
          BroadcastDate(id: 'd1', date: '2026-12-25'),
        ]);
        expect(await d1, await d2);

        final c1 = repository.getContents('p1', 'd1');
        final c2 = repository.getContents('p1', 'd1');
        expect(upstream.fetchContentsCalls, 1);

        contentsCompleter.completeError(const NetworkFailure(message: '离线'));
        await expectLater(c1, throwsA(isA<NetworkFailure>()));
        await expectLater(c2, throwsA(isA<NetworkFailure>()));

        // Failure was not cached; retry must hit upstream again.
        failContents = false;
        final recovered = await repository.getContents('p1', 'd1');
        expect(upstream.fetchContentsCalls, 2);
        expect(recovered.single.id, 'recovered');
      },
    );

    test(
      'evicts least-recently-used dates and contents entries at 64-entry cap',
      () async {
        final upstream = _FakeUpstreamDataSource();
        final repository = ProgrammeRepository(upstream, nowMs: () => 0);

        for (var i = 0; i < 64; i++) {
          await repository.getDates('p-$i');
        }
        // Touch p-0 so it moves to the MRU tail; p-1 becomes the LRU victim.
        await repository.getDates('p-0');
        expect(upstream.fetchDatesCalls, 64);

        await repository.getDates('p-64');
        expect(upstream.fetchDatesCalls, 65);

        await repository.getDates('p-0');
        expect(upstream.fetchDatesCalls, 65);

        await repository.getDates('p-1');
        expect(upstream.fetchDatesCalls, 66);

        for (var i = 0; i < 64; i++) {
          await repository.getContents('p', 'd-$i');
        }
        // Touch d-0 so d-1 becomes LRU for contents cache.
        await repository.getContents('p', 'd-0');
        expect(upstream.fetchContentsCalls, 64);

        await repository.getContents('p', 'd-64');
        expect(upstream.fetchContentsCalls, 65);
        expect(repository.currentCachedClips, hasLength(64));
        expect(
          repository.currentCachedClips.any((clip) => clip.dateId == 'd-1'),
          isFalse,
        );
        expect(
          repository.currentCachedClips.any((clip) => clip.dateId == 'd-0'),
          isTrue,
        );

        await repository.getContents('p', 'd-0');
        expect(upstream.fetchContentsCalls, 65);
        await repository.getContents('p', 'd-1');
        expect(upstream.fetchContentsCalls, 66);
      },
    );

    test(
      'watchCachedClips emits enriched MRU-first snapshots and clears cleanly',
      () async {
        final upstream = _FakeUpstreamDataSource()
          ..onFetchDates = (_) async => const <BroadcastDate>[
            BroadcastDate(id: 'd-old', date: '2026-12-24'),
            BroadcastDate(id: 'd-new', date: '2026-12-25'),
          ];
        final repository = ProgrammeRepository(upstream, nowMs: () => 0);

        final emissions = <List<CachedEditionClip>>[];
        final subscription = repository.watchCachedClips().listen(
          emissions.add,
        );
        await pumpEventQueue();

        expect(emissions.first, isEmpty);

        // Load contents before programmes/dates to verify metadata backfill.
        await repository.getContents('1916834567890123456', 'd-old');
        await repository.getContents('1916834567890123456', 'd-new');
        await repository.getProgrammes();
        await repository.getDates('1916834567890123456');
        await pumpEventQueue();

        final latestClips = repository.currentCachedClips;
        expect(latestClips, hasLength(2));
        expect(latestClips[0].dateId, 'd-new');
        expect(latestClips[0].programmeName, '四川新闻联播');
        expect(latestClips[0].broadcastDate, '2026-12-25');
        expect(latestClips[1].dateId, 'd-old');
        expect(latestClips[1].broadcastDate, '2026-12-24');

        expect(emissions.last, latestClips);

        repository.clearCache();
        await pumpEventQueue();

        expect(repository.currentCachedClips, isEmpty);
        expect(emissions.last, isEmpty);

        await subscription.cancel();
      },
    );

    test(
      'clearCache prevents in-flight pre-clear load from repopulating cache',
      () async {
        final completer = Completer<List<ProgrammeContent>>();
        final upstream = _FakeUpstreamDataSource()
          ..onFetchContents = (_, _) => completer.future;
        final repository = ProgrammeRepository(upstream, nowMs: () => 0);

        final inFlight = repository.getContents('p1', 'd1');
        repository.clearCache();

        completer.complete(const <ProgrammeContent>[
          ProgrammeContent(
            id: 'late',
            title: '不应回填',
            coverUrl: null,
            videoUrl: 'https://fscgc.scgchc.com/late.mp4',
            standardVideoUrl: null,
            pubTime: null,
            playable: true,
          ),
        ]);
        await inFlight;

        expect(repository.currentCachedClips, isEmpty);
        expect(upstream.fetchContentsCalls, 1);

        await repository.getContents('p1', 'd1');
        expect(upstream.fetchContentsCalls, 2);
      },
    );

    test(
      'stale pre-refresh getProgrammes and getDates do not regress cached clips metadata',
      () async {
        final staleProgrammesCompleter = Completer<List<Programme>>();
        final freshProgrammesCompleter = Completer<List<Programme>>();
        final staleDatesCompleter = Completer<List<BroadcastDate>>();
        final freshDatesCompleter = Completer<List<BroadcastDate>>();

        var programmesCall = 0;
        var datesCall = 0;

        final upstream = _FakeUpstreamDataSource();
        upstream.onFetchProgrammes = () {
          programmesCall++;
          return programmesCall == 1
              ? staleProgrammesCompleter.future
              : freshProgrammesCompleter.future;
        };
        upstream.onFetchDates = (_) {
          datesCall++;
          return datesCall == 1
              ? staleDatesCompleter.future
              : freshDatesCompleter.future;
        };

        final repository = ProgrammeRepository(upstream, nowMs: () => 0);
        final emissions = <List<CachedEditionClip>>[];
        final subscription = repository.watchCachedClips().listen(
          emissions.add,
        );
        await pumpEventQueue();

        await repository.getContents('p1', 'd1');

        final oldProgrammesFuture = repository.getProgrammes();
        final freshProgrammesFuture = repository.getProgrammes(
          forceRefresh: true,
        );
        freshProgrammesCompleter.complete(const <Programme>[
          Programme(id: 'p1', name: '新节目名', coverUrl: null),
        ]);
        await freshProgrammesFuture;
        await pumpEventQueue();

        expect(repository.currentCachedClips.single.programmeName, '新节目名');

        staleProgrammesCompleter.complete(const <Programme>[
          Programme(id: 'p1', name: '旧节目名', coverUrl: null),
        ]);
        await oldProgrammesFuture;
        await pumpEventQueue();

        expect(repository.currentCachedClips.single.programmeName, '新节目名');
        expect(
          emissions.any(
            (list) => list.any((clip) => clip.programmeName == '旧节目名'),
          ),
          isFalse,
        );

        final oldDatesFuture = repository.getDates('p1');
        final freshDatesFuture = repository.getDates('p1', forceRefresh: true);
        freshDatesCompleter.complete(const <BroadcastDate>[
          BroadcastDate(id: 'd1', date: '2026-12-26'),
        ]);
        await freshDatesFuture;
        await pumpEventQueue();

        expect(
          repository.currentCachedClips.single.broadcastDate,
          '2026-12-26',
        );

        staleDatesCompleter.complete(const <BroadcastDate>[
          BroadcastDate(id: 'd1', date: '2026-12-20'),
        ]);
        await oldDatesFuture;
        await pumpEventQueue();

        expect(
          repository.currentCachedClips.single.broadcastDate,
          '2026-12-26',
        );
        expect(
          emissions.any(
            (list) => list.any((clip) => clip.broadcastDate == '2026-12-20'),
          ),
          isFalse,
        );

        await subscription.cancel();
      },
    );

    test(
      'prunes broadcast date metadata when programmes are evicted from dates cache',
      () async {
        final upstream = _FakeUpstreamDataSource();
        final repository = ProgrammeRepository(upstream, nowMs: () => 0);

        // Keep p-cached-content in contentsCache while pushing it past the 64-entry dates cap.
        await repository.getDates('p-cached-content');
        await repository.getContents('p-cached-content', 'd-p-cached-content');

        // Load dates for p-evicted without caching its contents, then evict both from datesCache.
        await repository.getDates('p-evicted');
        for (var i = 0; i < 64; i++) {
          await repository.getDates('p-fill-$i');
        }

        // Programme still retained in contentsCache keeps its enriched broadcastDate.
        final retainedClip = repository.currentCachedClips.firstWhere(
          (clip) => clip.programmeId == 'p-cached-content',
        );
        expect(retainedClip.broadcastDate, '2026-12-25');

        // Programme evicted from datesCache and absent from contentsCache was pruned.
        await repository.getContents('p-evicted', 'd-p-evicted');
        final evictedClip = repository.currentCachedClips.firstWhere(
          (clip) => clip.programmeId == 'p-evicted',
        );
        expect(evictedClip.broadcastDate, isNull);
      },
    );

    test(
      'does not let stale pre-refresh request overwrite cache when forceRefresh fails',
      () async {
        final slowStale = Completer<List<Programme>>();
        final failingRefresh = Completer<List<Programme>>();
        var calls = 0;

        final upstream = _FakeUpstreamDataSource()
          ..onFetchProgrammes = () {
            calls++;
            if (calls == 1) return slowStale.future;
            if (calls == 2) return failingRefresh.future;
            return Future<List<Programme>>.value(const <Programme>[
              Programme(id: 'p-fresh', name: '最新目录', coverUrl: null),
            ]);
          };

        final repository = ProgrammeRepository(upstream, nowMs: () => 0);
        addTearDown(repository.dispose);

        final staleFuture = repository.getProgrammes();
        final refreshFuture = repository.getProgrammes(forceRefresh: true);

        failingRefresh.completeError(const NetworkFailure());
        await expectLater(refreshFuture, throwsA(isA<NetworkFailure>()));

        slowStale.complete(const <Programme>[
          Programme(id: 'p-stale', name: '旧目录', coverUrl: null),
        ]);
        await staleFuture;

        // Stale load must not have committed into the cache; next read fetches fresh.
        expect(repository.cachedProgrammes, isNull);
        final fresh = await repository.getProgrammes();
        expect(fresh.single.id, 'p-fresh');
      },
    );

    test(
      'currentCachedClips drops expired editions once contentsTtl elapses',
      () async {
        var nowMs = 0;
        final upstream = _FakeUpstreamDataSource();
        final repository = ProgrammeRepository(upstream, nowMs: () => nowMs);
        addTearDown(repository.dispose);

        await repository.getContents('p1', 'd1');
        expect(repository.currentCachedClips, hasLength(1));

        nowMs += ProgrammeRepository.contentsTtl.inMilliseconds + 1;
        expect(repository.currentCachedClips, isEmpty);
      },
    );
  });
}
