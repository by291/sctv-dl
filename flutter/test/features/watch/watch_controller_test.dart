import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/app/routes.dart';
import 'package:sctv_mobile/core/media/sctv_playback_controller.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/watch/watch_controller.dart';
import 'package:sctv_mobile/features/watch/watch_session_loader.dart';

import '../../fakes/fake_repositories.dart';
import '../../fakes/fake_video_engine.dart';

void main() {
  group('WatchSessionLoader & WatchController', () {
    test(
      'formatEpisodeTimestamp shortens standard timestamps and preserves custom',
      () {
        expect(formatEpisodeTimestamp('2026-12-26 19:00:00'), '12-26 19:00');
        expect(formatEpisodeTimestamp('  2026-01-05 08:30  '), '01-05 08:30');
        expect(formatEpisodeTimestamp('今晚播出'), '今晚播出');
        expect(formatEpisodeTimestamp('   '), '');
        expect(formatEpisodeTimestamp(null), '');
      },
    );

    test(
      'loadOfflineQueue handles empty closed download stream cleanly',
      () async {
        final downloadRepo = _EmptyStreamDownloadRepository();
        final programmeRepo = FakeProgrammeRepository();
        addTearDown(programmeRepo.dispose);

        final loader = WatchSessionLoader(
          programmeRepository: programmeRepo,
          downloadRepository: downloadRepo,
        );

        final result = await loader.loadOfflineQueue(
          targetContentId: 'missing',
        );
        expect(result.queue, isEmpty);
        expect(result.targetIndex, -1);
      },
    );

    test('loadOfflineQueue reads ReplayValueStream snapshot cleanly', () async {
      final downloadRepo = FakeDownloadRepository();
      final programmeRepo = FakeProgrammeRepository();
      addTearDown(() async {
        await downloadRepo.dispose();
        programmeRepo.dispose();
      });

      downloadRepo.seedCompleted(
        const DownloadTaskRecord(
          contentId: 'off-1',
          programmeId: '1001',
          programmeName: '四川新闻联播',
          dateId: 'd-1',
          broadcastDate: '2026-12-26',
          title: '离线一',
          coverUrl: null,
          sourceUrl: 'https://fscgc.scgchc.com/off1.mp4',
          qualityLabel: '原画',
          sanitizedFilename: 'off1.mp4',
          status: DownloadStatus.completed,
          localFilePath: '/tmp/off1.mp4',
          updatedAtEpochMs: 1000,
        ),
      );

      final loader = WatchSessionLoader(
        programmeRepository: programmeRepo,
        downloadRepository: downloadRepo,
      );

      final result = await loader.loadOfflineQueue(targetContentId: 'off-1');
      expect(result.queue, hasLength(1));
      expect(result.targetIndex, 0);
    });

    test(
      'WatchController delegates archive indexing through broadcastDateIndexBuilderProvider',
      () async {
        final fakeEngine = FakeVideoEngine(autoEmitReadyOnLoad: true);
        final programmeRepo = FakeProgrammeRepository(
          programmes: const <Programme>[
            Programme(id: '1001', name: '四川新闻联播', coverUrl: null),
          ],
          datesByProgramme: const <String, List<BroadcastDate>>{
            '1001': <BroadcastDate>[
              BroadcastDate(id: 'd-1', date: '2026-12-26'),
            ],
          },
          contentsByKey: const <String, List<ProgrammeContent>>{
            'd-1': <ProgrammeContent>[
              ProgrammeContent(
                id: 'c-1',
                title: '新闻测试',
                coverUrl: null,
                videoUrl: 'https://fscgc.scgchc.com/c1.mp4',
                standardVideoUrl: null,
                pubTime: '2026-12-26 19:00:00',
                playable: true,
              ),
            ],
          },
        );
        final downloadRepo = FakeDownloadRepository();
        final historyRepo = FakeWatchHistoryRepository();
        final savedRepo = FakeSavedVideoRepository();
        final prefsRepo = FakePreferencesRepository();
        var builderCalls = 0;

        final container = ProviderContainer(
          overrides: [
            sctvVideoEngineProvider.overrideWithValue(fakeEngine),
            sctvMediaSessionSinkProvider.overrideWithValue(null),
            programmeRepositoryProvider.overrideWithValue(programmeRepo),
            downloadRepositoryProvider.overrideWithValue(downloadRepo),
            watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
            savedVideoRepositoryProvider.overrideWithValue(savedRepo),
            preferencesRepositoryProvider.overrideWithValue(prefsRepo),
            broadcastDateIndexBuilderProvider.overrideWithValue((dates) async {
              builderCalls++;
              return BroadcastDateIndex.fromDates(dates);
            }),
          ],
        );
        addTearDown(() async {
          container.dispose();
          fakeEngine.disposeSync();
          programmeRepo.dispose();
          await downloadRepo.dispose();
          await historyRepo.dispose();
          await savedRepo.dispose();
          prefsRepo.dispose();
        });

        const args = WatchRouteArgs(programmeId: '1001');
        final sub = container.listen(watchControllerProvider(args), (_, _) {});
        addTearDown(sub.close);

        await Future<void>.delayed(Duration.zero);
        await container.read(watchControllerProvider(args).notifier).load();

        final state = container.read(watchControllerProvider(args));
        expect(builderCalls, greaterThanOrEqualTo(1));
        expect(state.isLoading, isFalse);
        expect(state.programmeName, '四川新闻联播');
        expect(state.selectedDate, '2026-12-26');
        expect(state.contents, hasLength(1));
      },
    );

    testWidgets(
      'WatchController loads missing offlineContentId cleanly inside FakeAsync',
      (tester) async {
        final fakeEngine = FakeVideoEngine(autoEmitReadyOnLoad: true);
        final programmeRepo = FakeProgrammeRepository();
        final downloadRepo = FakeDownloadRepository();
        final historyRepo = FakeWatchHistoryRepository();
        final savedRepo = FakeSavedVideoRepository();
        final prefsRepo = FakePreferencesRepository();

        final container = ProviderContainer(
          overrides: [
            sctvVideoEngineProvider.overrideWithValue(fakeEngine),
            sctvMediaSessionSinkProvider.overrideWithValue(null),
            programmeRepositoryProvider.overrideWithValue(programmeRepo),
            downloadRepositoryProvider.overrideWithValue(downloadRepo),
            watchHistoryRepositoryProvider.overrideWithValue(historyRepo),
            savedVideoRepositoryProvider.overrideWithValue(savedRepo),
            preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          ],
        );
        addTearDown(() async {
          container.dispose();
          fakeEngine.disposeSync();
          programmeRepo.dispose();
          await downloadRepo.dispose();
          await historyRepo.dispose();
          await savedRepo.dispose();
          prefsRepo.dispose();
        });

        const args = WatchRouteArgs(offlineContentId: 'deleted-clip');
        final sub = container.listen(watchControllerProvider(args), (_, _) {});
        addTearDown(sub.close);

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final state = container.read(watchControllerProvider(args));
        final playback = container.read(sctvPlaybackControllerProvider);
        expect(state.isLoading, isFalse, reason: 'WatchState: $state');
        expect(state.errorMessage, '未找到该离线视频，可能已被删除');
        expect(playback.status.name, 'idle', reason: 'Playback: $playback');
      },
    );
  });
}

final class _EmptyStreamDownloadRepository extends FakeDownloadRepository {
  @override
  Stream<List<DownloadTaskRecord>> watchAll() =>
      const Stream<List<DownloadTaskRecord>>.empty();
}
