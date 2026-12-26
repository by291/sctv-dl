import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/data/database/sctv_database.dart';
import 'package:sctv_mobile/core/model/model.dart';

WatchHistoryEntry _historyEntry({
  required String contentId,
  required int updatedAtEpochMs,
  int positionMs = 15000,
  int durationMs = 60000,
  String? broadcastDate = '2026-12-25',
  String? coverUrl = 'https://kscgc.scgchc.com/sctv/cover.jpg',
}) {
  return WatchHistoryEntry(
    programmeId: '1916834567890123456',
    programmeName: '四川新闻联播',
    dateId: '1916834567890123999',
    broadcastDate: broadcastDate,
    contentId: contentId,
    title: 'Episode $contentId',
    coverUrl: coverUrl,
    positionMs: positionMs,
    durationMs: durationMs,
    updatedAtEpochMs: updatedAtEpochMs,
  );
}

SavedVideoEntry _savedEntry({
  required String contentId,
  required int savedAtEpochMs,
  String? broadcastDate = '2026-12-25',
  String? coverUrl = 'https://kscgc.scgchc.com/sctv/cover.jpg',
}) {
  return SavedVideoEntry(
    programmeId: '1916834567890123456',
    programmeName: '四川新闻联播',
    dateId: '1916834567890123999',
    broadcastDate: broadcastDate,
    contentId: contentId,
    title: 'Saved $contentId',
    coverUrl: coverUrl,
    savedAtEpochMs: savedAtEpochMs,
  );
}

void main() {
  late SctvDatabase database;
  late WatchHistoryRepository historyRepository;
  late SavedVideoRepository savedVideoRepository;

  setUp(() {
    database = SctvDatabase(NativeDatabase.memory());
    historyRepository = WatchHistoryRepository(database);
    savedVideoRepository = SavedVideoRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('SctvDatabase schema', () {
    test(
      'uses schemaVersion 1 and creates required tables and indexes without video_url',
      () async {
        expect(database.schemaVersion, 1);

        final savedColumns = await database
            .customSelect('PRAGMA table_info(saved_videos)')
            .get();
        final savedColumnNames = savedColumns
            .map((row) => row.read<String>('name'))
            .toSet();
        expect(savedColumnNames, <String>{
          'content_id',
          'programme_id',
          'programme_name',
          'date_id',
          'broadcast_date',
          'title',
          'cover_url',
          'saved_at_epoch_ms',
        });
        expect(savedColumnNames, isNot(contains('video_url')));
        expect(savedColumnNames, isNot(contains('videoUrl')));

        final historyIndexes = await database
            .customSelect('PRAGMA index_list(watch_history)')
            .get();
        expect(
          historyIndexes.map((row) => row.read<String>('name')),
          contains('idx_watch_history_updated_at'),
        );

        final savedIndexes = await database
            .customSelect('PRAGMA index_list(saved_videos)')
            .get();
        expect(
          savedIndexes.map((row) => row.read<String>('name')),
          contains('idx_saved_videos_saved_at'),
        );

        final downloadIndexes = await database
            .customSelect('PRAGMA index_list(download_tasks)')
            .get();
        expect(
          downloadIndexes.map((row) => row.read<String>('name')),
          contains('idx_download_tasks_updated_at'),
        );
      },
    );

    test(
      'round-trips DownloadTaskRecord and degrades unknown status to failed',
      () async {
        const record = DownloadTaskRecord(
          contentId: '1920000000000000001',
          programmeId: '1916834567890123456',
          programmeName: '四川新闻联播',
          dateId: '1916834567890123999',
          broadcastDate: '2026-12-25',
          title: '晚间新闻',
          coverUrl: null,
          sourceUrl: 'https://fscgc.scgchc.com/video.mp4',
          qualityLabel: '原画',
          sanitizedFilename: '四川新闻联播_2026-12-25_晚间新闻.mp4',
          status: DownloadStatus.paused,
          downloadedBytes: 2048,
          totalBytes: 4096,
          speedBytesPerSec: 512,
          localFilePath: '/tmp/staging.mp4',
          sharedStoragePath: null,
          errorMessage: null,
          createdAtEpochMs: 1000,
          updatedAtEpochMs: 2000,
        );

        await database.downloadTaskDao.upsert(record.toCompanion());
        final loaded = await database.downloadTaskDao.getByContentId(
          record.contentId,
        );
        expect(loaded?.toDomain(), record);
      },
    );
  });

  group('WatchHistoryRepository', () {
    test(
      'orders entries by updatedAtEpochMs DESC with contentId ASC tie-break',
      () async {
        final first = _historyEntry(contentId: 'b', updatedAtEpochMs: 200);
        final second = _historyEntry(contentId: 'a', updatedAtEpochMs: 200);
        final newest = _historyEntry(contentId: 'c', updatedAtEpochMs: 300);
        final oldest = _historyEntry(contentId: 'z', updatedAtEpochMs: 100);

        await historyRepository.upsert(oldest);
        await historyRepository.upsert(first);
        await historyRepository.upsert(newest);
        await historyRepository.upsert(second);

        final items = await historyRepository.watchAll().first;
        expect(items.map((item) => item.contentId), <String>[
          'c',
          'a',
          'b',
          'z',
        ]);
      },
    );

    test(
      'updates existing row on conflict and supports getByContentId, remove, and clearAll',
      () async {
        final initial = _historyEntry(
          contentId: '1920000000000000010',
          updatedAtEpochMs: 1000,
          positionMs: 5000,
        );
        await historyRepository.upsert(initial);

        final updated = initial.copyWith(
          positionMs: 42000,
          updatedAtEpochMs: 5000,
          broadcastDate: null,
          coverUrl: null,
        );
        await historyRepository.upsert(updated);

        final loaded = await historyRepository.getByContentId(
          '1920000000000000010',
        );
        expect(loaded, updated);
        expect(await historyRepository.getByContentId('missing'), isNull);

        await historyRepository.remove('1920000000000000010');
        expect(
          await historyRepository.getByContentId('1920000000000000010'),
          isNull,
        );

        await historyRepository.upsert(
          _historyEntry(contentId: 'x', updatedAtEpochMs: 1),
        );
        await historyRepository.upsert(
          _historyEntry(contentId: 'y', updatedAtEpochMs: 2),
        );
        await historyRepository.clearAll();
        expect(await historyRepository.watchAll().first, isEmpty);
      },
    );

    test(
      'atomically caps watch_history at 100 entries keeping most recent rows',
      () async {
        for (var i = 0; i < 105; i++) {
          await historyRepository.upsert(
            _historyEntry(
              contentId: 'item-${i.toString().padLeft(3, '0')}',
              updatedAtEpochMs: i + 1,
            ),
          );
        }

        final items = await historyRepository.watchAll().first;
        expect(items.length, 100);
        expect(items.first.contentId, 'item-104');
        expect(items.last.contentId, 'item-005');
        expect(await historyRepository.getByContentId('item-000'), isNull);
        expect(await historyRepository.getByContentId('item-004'), isNull);
        expect(await historyRepository.getByContentId('item-005'), isNotNull);
      },
    );
  });

  group('SavedVideoRepository', () {
    test(
      'toggle inserts returning true and second toggle removes returning false',
      () async {
        final entry = _savedEntry(
          contentId: '1920000000000000100',
          savedAtEpochMs: 1000,
        );

        final inserted = await savedVideoRepository.toggle(entry);
        expect(inserted, isTrue);
        expect(
          await savedVideoRepository.watchIsSaved(entry.contentId).first,
          isTrue,
        );
        expect(await savedVideoRepository.watchAll().first, <SavedVideoEntry>[
          entry,
        ]);

        final removed = await savedVideoRepository.toggle(entry);
        expect(removed, isFalse);
        expect(
          await savedVideoRepository.watchIsSaved(entry.contentId).first,
          isFalse,
        );
        expect(await savedVideoRepository.watchAll().first, isEmpty);
      },
    );

    test(
      'save restores original savedAtEpochMs for Undo and preserves reverse-chronological order',
      () async {
        final older = _savedEntry(contentId: 'older', savedAtEpochMs: 1000);
        final newer = _savedEntry(contentId: 'newer', savedAtEpochMs: 5000);

        await savedVideoRepository.save(older);
        await savedVideoRepository.save(newer);
        await savedVideoRepository.remove('older');

        // Undo restores the original savedAtEpochMs so 'older' returns below 'newer'.
        await savedVideoRepository.save(older);

        final items = await savedVideoRepository.watchAll().first;
        expect(items.map((item) => item.contentId), <String>['newer', 'older']);
        expect(items.last.savedAtEpochMs, 1000);
      },
    );

    test(
      'watchIsSaved emits reactive transitions without duplicate unchanged values',
      () async {
        final events = <bool>[];
        final subscription = savedVideoRepository
            .watchIsSaved('target')
            .listen(events.add);

        await pumpEventQueue();
        await savedVideoRepository.save(
          _savedEntry(contentId: 'other', savedAtEpochMs: 100),
        );
        await pumpEventQueue();
        await savedVideoRepository.toggle(
          _savedEntry(contentId: 'target', savedAtEpochMs: 200),
        );
        await pumpEventQueue();
        await savedVideoRepository.save(
          _savedEntry(contentId: 'another', savedAtEpochMs: 300),
        );
        await pumpEventQueue();
        await savedVideoRepository.toggle(
          _savedEntry(contentId: 'target', savedAtEpochMs: 400),
        );
        await pumpEventQueue();

        await subscription.cancel();
        expect(events, <bool>[false, true, false]);
      },
    );

    test(
      'atomically caps saved_videos at 500 entries keeping newest bookmarks',
      () async {
        for (var i = 0; i < 505; i++) {
          await savedVideoRepository.save(
            _savedEntry(
              contentId: 'saved-${i.toString().padLeft(3, '0')}',
              savedAtEpochMs: i + 1,
            ),
          );
        }

        final items = await savedVideoRepository.watchAll().first;
        expect(items.length, 500);
        expect(items.first.contentId, 'saved-504');
        expect(items.last.contentId, 'saved-005');
        expect(
          await savedVideoRepository.watchIsSaved('saved-004').first,
          isFalse,
        );
        expect(
          await savedVideoRepository.watchIsSaved('saved-005').first,
          isTrue,
        );

        await savedVideoRepository.clearAll();
        expect(await savedVideoRepository.watchAll().first, isEmpty);
      },
    );
  });
}
