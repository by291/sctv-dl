import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';

void main() {
  group('UserPreferences', () {
    test('defaults match approved product contract', () {
      const defaults = UserPreferences.defaults;

      expect(defaults.themeMode, ThemePreference.system);
      expect(defaults.useDynamicColor, isFalse);
      expect(defaults.pinnedProgrammeIds, isEmpty);
      expect(defaults.defaultPlaybackSpeed, 1.0);
      expect(defaults.autoPlay, isTrue);
      expect(defaults.autoPlayNext, isTrue);
      expect(defaults.defaultDownloadQuality, DownloadQuality.original);
      expect(defaults.wifiOnlyDownloads, isFalse);
    });

    test('supports value equality with list contents and copyWith updates', () {
      const first = UserPreferences(pinnedProgrammeIds: ['101', '202']);
      const second = UserPreferences(pinnedProgrammeIds: ['101', '202']);

      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));

      final updated = first.copyWith(
        themeMode: ThemePreference.dark,
        defaultPlaybackSpeed: 1.5,
        autoPlay: false,
        defaultDownloadQuality: DownloadQuality.standard,
      );

      expect(updated.themeMode, ThemePreference.dark);
      expect(updated.defaultPlaybackSpeed, 1.5);
      expect(updated.autoPlay, isFalse);
      expect(updated.autoPlayNext, isTrue);
      expect(updated.defaultDownloadQuality, DownloadQuality.standard);
      expect(updated.pinnedProgrammeIds, ['101', '202']);
      expect(updated, isNot(equals(first)));
    });
  });

  group('programme models', () {
    test(
      'Programme supports equality, hashCode, and clearing nullable coverUrl via copyWith',
      () {
        const programme = Programme(
          id: '1916834567890123456',
          name: '四川新闻联播',
          coverUrl: 'https://kscgc.scgchc.com/sctv/cover.jpg',
        );
        const duplicate = Programme(
          id: '1916834567890123456',
          name: '四川新闻联播',
          coverUrl: 'https://kscgc.scgchc.com/sctv/cover.jpg',
        );

        expect(programme, equals(duplicate));
        expect(programme.hashCode, equals(duplicate.hashCode));

        final cleared = programme.copyWith(coverUrl: null);
        expect(cleared.coverUrl, isNull);
        expect(cleared.id, '1916834567890123456');
      },
    );

    test(
      'BroadcastDate and ProgrammeContent support value semantics and copyWith',
      () {
        const date = BroadcastDate(id: '2026122501', date: '2026-12-25');
        expect(
          date.copyWith(date: '2026-12-24'),
          const BroadcastDate(id: '2026122501', date: '2026-12-24'),
        );

        const content = ProgrammeContent(
          id: '1916834567890123457',
          title: '今日要闻',
          coverUrl: 'https://kscgc.scgchc.com/sctv/a.jpg',
          videoUrl: 'https://fscgc.scgchc.com/a.mp4',
          standardVideoUrl: 'https://fscgc.scgchc.com/a-sd.mp4',
          pubTime: '2026-12-25 18:30:00',
          playable: true,
        );

        final degraded = content.copyWith(
          videoUrl: null,
          standardVideoUrl: null,
          playable: false,
        );
        expect(degraded.videoUrl, isNull);
        expect(degraded.standardVideoUrl, isNull);
        expect(degraded.playable, isFalse);
        expect(degraded.title, '今日要闻');
      },
    );
  });

  group('library models', () {
    test(
      'WatchHistoryEntry, SavedVideoEntry, and DownloadTaskRecord support copyWith and equality',
      () {
        const history = WatchHistoryEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-25',
          contentId: 'c1',
          title: '今日头条',
          coverUrl: null,
          positionMs: 12000,
          durationMs: 60000,
          updatedAtEpochMs: 1700000000000,
        );
        expect(history.copyWith(positionMs: 30000).positionMs, 30000);
        expect(
          history,
          equals(
            const WatchHistoryEntry(
              programmeId: 'p1',
              programmeName: '四川新闻联播',
              dateId: 'd1',
              broadcastDate: '2026-12-25',
              contentId: 'c1',
              title: '今日头条',
              coverUrl: null,
              positionMs: 12000,
              durationMs: 60000,
              updatedAtEpochMs: 1700000000000,
            ),
          ),
        );

        const saved = SavedVideoEntry(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-25',
          contentId: 'c1',
          title: '今日头条',
          coverUrl: 'https://kscgc.scgchc.com/a.jpg',
          savedAtEpochMs: 1700000000001,
        );
        expect(saved.copyWith(coverUrl: null).coverUrl, isNull);

        const task = DownloadTaskRecord(
          contentId: 'c1',
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          dateId: 'd1',
          broadcastDate: '2026-12-25',
          title: '今日头条',
          coverUrl: null,
          sourceUrl: 'https://fscgc.scgchc.com/a.mp4',
          qualityLabel: '原画',
          sanitizedFilename: '2026-12-25_今日头条.mp4',
          status: DownloadStatus.queued,
        );
        final completed = task.copyWith(
          status: DownloadStatus.completed,
          downloadedBytes: 1024,
          totalBytes: 1024,
          sharedStoragePath: 'Movies/SCTV/2026-12-25_今日头条.mp4',
        );
        expect(completed.status, DownloadStatus.completed);
        expect(completed.totalBytes, 1024);
        expect(task.totalBytes, -1);
        expect(completed.sharedStoragePath, 'Movies/SCTV/2026-12-25_今日头条.mp4');
      },
    );
  });

  group('ProgrammeFailure', () {
    test(
      'sealed hierarchy covers all failure kinds with localized Chinese messages',
      () {
        const failures = <ProgrammeFailure>[
          TimeoutFailure(),
          HttpFailure(statusCode: 502),
          BusinessFailure(code: 500, message: '接口异常'),
          MalformedFailure(),
          NetworkFailure(),
          StorageFailure(),
        ];

        final labels = failures.map(
          (failure) => switch (failure) {
            TimeoutFailure() => 'timeout',
            HttpFailure(:final statusCode) => 'http:$statusCode',
            BusinessFailure(:final code) => 'business:$code',
            MalformedFailure() => 'malformed',
            NetworkFailure() => 'network',
            StorageFailure() => 'storage',
          },
        );

        expect(labels, [
          'timeout',
          'http:502',
          'business:500',
          'malformed',
          'network',
          'storage',
        ]);
        for (final failure in failures) {
          expect(failure.message.trim(), isNotEmpty);
          expect(failure, isA<Exception>());
        }
        expect(
          const HttpFailure(statusCode: 502),
          equals(const HttpFailure(statusCode: 502)),
        );
      },
    );
  });
}
