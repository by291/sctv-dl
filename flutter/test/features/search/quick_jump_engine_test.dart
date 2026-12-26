import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/search/pinyin_matcher.dart';
import 'package:sctv_mobile/features/search/quick_jump_engine.dart';

void main() {
  const programmes = <Programme>[
    Programme(
      id: 'p1',
      name: '四川新闻联播',
      coverUrl: 'https://kscgc.scgchc.com/p1.jpg',
    ),
    Programme(
      id: 'p2',
      name: '早安四川',
      coverUrl: 'https://kscgc.scgchc.com/p2.jpg',
    ),
    Programme(
      id: 'p3',
      name: '超安逸',
      coverUrl: 'https://kscgc.scgchc.com/p3.jpg',
    ),
    Programme(
      id: 'p4',
      name: '四川观察',
      coverUrl: 'https://kscgc.scgchc.com/p4.jpg',
    ),
    Programme(
      id: 'p5',
      name: '今日视点',
      coverUrl: 'https://kscgc.scgchc.com/p5.jpg',
    ),
    Programme(
      id: 'p6',
      name: '阳光政务',
      coverUrl: 'https://kscgc.scgchc.com/p6.jpg',
    ),
    Programme(
      id: 'p7',
      name: '法治视野',
      coverUrl: 'https://kscgc.scgchc.com/p7.jpg',
    ),
  ];

  final savedVideos = <SavedVideoEntry>[
    const SavedVideoEntry(
      programmeId: 'p1',
      programmeName: '四川新闻联播',
      dateId: 'd1',
      broadcastDate: '2026-01-10',
      contentId: 'c1',
      title: '重庆与四川协同发展新进展',
      coverUrl: 'https://kscgc.scgchc.com/c1.jpg',
      savedAtEpochMs: 1700000000400,
    ),
    const SavedVideoEntry(
      programmeId: 'p2',
      programmeName: '早安四川',
      dateId: 'd2',
      broadcastDate: '2026-01-09',
      contentId: 'c2',
      title: '都江堰水利工程冬修完成',
      coverUrl: null,
      savedAtEpochMs: 1700000000300,
    ),
    const SavedVideoEntry(
      programmeId: 'p3',
      programmeName: '超安逸',
      dateId: 'd3',
      broadcastDate: '2026-01-08',
      contentId: 'c3',
      title: '乐山美食节周末启幕',
      coverUrl: null,
      savedAtEpochMs: 1700000000200,
    ),
    const SavedVideoEntry(
      programmeId: 'p4',
      programmeName: '四川观察',
      dateId: 'd4',
      broadcastDate: '2026-01-07',
      contentId: 'c4',
      title: '阆中古城新春灯会预热',
      coverUrl: null,
      savedAtEpochMs: 1700000000100,
    ),
    const SavedVideoEntry(
      programmeId: 'p5',
      programmeName: '今日视点',
      dateId: 'd5',
      broadcastDate: '2026-01-06',
      contentId: 'c5',
      title: '四川交通建设年度盘点',
      coverUrl: null,
      savedAtEpochMs: 1700000000050,
    ),
  ];

  final watchHistory = <WatchHistoryEntry>[
    const WatchHistoryEntry(
      programmeId: 'p1',
      programmeName: '四川新闻联播',
      dateId: 'd1',
      broadcastDate: '2026-01-10',
      contentId: 'c1',
      title: '重庆与四川协同发展新进展',
      coverUrl: 'https://kscgc.scgchc.com/c1.jpg',
      positionMs: 30000,
      durationMs: 120000,
      updatedAtEpochMs: 1700000001000,
    ),
    const WatchHistoryEntry(
      programmeId: 'p2',
      programmeName: '早安四川',
      dateId: 'd2',
      broadcastDate: '2026-01-09',
      contentId: 'h2',
      title: '四川早间天气预报',
      coverUrl: null,
      positionMs: 60000,
      durationMs: 60000,
      updatedAtEpochMs: 1700000000900,
    ),
    const WatchHistoryEntry(
      programmeId: 'p3',
      programmeName: '超安逸',
      dateId: 'd3',
      broadcastDate: '2026-01-08',
      contentId: 'h3',
      title: '四川乡村旅游推荐',
      coverUrl: null,
      positionMs: 0,
      durationMs: 90000,
      updatedAtEpochMs: 1700000000800,
    ),
    const WatchHistoryEntry(
      programmeId: 'p4',
      programmeName: '四川观察',
      dateId: 'd4',
      broadcastDate: '2026-01-07',
      contentId: 'h4',
      title: '四川科技成果发布会',
      coverUrl: null,
      positionMs: 15000,
      durationMs: 75000,
      updatedAtEpochMs: 1700000000700,
    ),
    const WatchHistoryEntry(
      programmeId: 'p5',
      programmeName: '今日视点',
      dateId: 'd5',
      broadcastDate: '2026-01-06',
      contentId: 'h5',
      title: '四川能源保供进行时',
      coverUrl: null,
      positionMs: 10000,
      durationMs: 100000,
      updatedAtEpochMs: 1700000000600,
    ),
  ];

  final cachedClips = <CachedEditionClip>[
    const CachedEditionClip(
      programmeId: 'p1',
      programmeName: '四川新闻联播',
      dateId: 'd1',
      broadcastDate: '2026-01-10',
      content: ProgrammeContent(
        id: 'c1',
        title: '重庆与四川协同发展新进展',
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/c1.mp4',
        standardVideoUrl: null,
        pubTime: '2026-01-10 18:30:00',
        playable: true,
      ),
    ),
    const CachedEditionClip(
      programmeId: 'p2',
      programmeName: '早安四川',
      dateId: 'd2',
      broadcastDate: '2026-01-09',
      content: ProgrammeContent(
        id: 'h2',
        title: '四川早间天气预报',
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/h2.mp4',
        standardVideoUrl: null,
        pubTime: '2026-01-09 07:30:00',
        playable: true,
      ),
    ),
    const CachedEditionClip(
      programmeId: 'p1',
      programmeName: '四川新闻联播',
      dateId: 'd1',
      broadcastDate: '2026-01-10',
      content: ProgrammeContent(
        id: 'clip-unplayable',
        title: '四川新闻联播历史无源片段',
        coverUrl: null,
        videoUrl: null,
        standardVideoUrl: null,
        pubTime: '2026-01-10 18:35:00',
        playable: false,
      ),
    ),
    const CachedEditionClip(
      programmeId: 'p1',
      programmeName: '四川新闻联播',
      dateId: 'd1',
      broadcastDate: '2026-01-10',
      content: ProgrammeContent(
        id: 'clip-playable',
        title: '四川乡村振兴一线观察',
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/clip.mp4',
        standardVideoUrl: null,
        pubTime: '2026-01-10 18:40:00',
        playable: true,
      ),
    ),
  ];

  final referenceNow = DateTime(2026, 1, 10, 14, 30);
  final matcher = PinyinMatcher();
  final engine = QuickJumpEngine();

  group('PinyinMatcher', () {
    test(
      'scores literal, pinyin initials, full pinyin, and multi-token matches in priority order',
      () {
        expect(matcher.scoreMatch('四川新闻联播', '四川新闻联播'), 100);
        expect(matcher.scoreMatch('四川新闻联播', '四川新闻'), 90);
        expect(matcher.scoreMatch('四川新闻联播', '新闻联播'), 80);
        expect(matcher.scoreMatch('四川新闻联播', 'scxwlb'), 70);
        expect(matcher.scoreMatch('四川新闻联播', 'xwlb'), 60);
        expect(matcher.scoreMatch('四川新闻联播', 'sichuanxinwen'), 50);
        expect(matcher.scoreMatch('四川新闻联播', 'xinwenlianbo'), 40);
        expect(matcher.scoreMatch('四川新闻联播', 'sc 联播'), 30);
        expect(matcher.scoreMatch('四川新闻联播', '不存在'), isNull);
        expect(matcher.scoreMatch('四川新闻联播', '   '), isNull);
        expect(matcher.scoreMatch('', 'sc'), isNull);
      },
    );

    test('applies Sichuan polyphone overrides for 重庆, 都江堰, 乐山, and 阆中', () {
      expect(matcher.scoreMatch('重庆要闻', 'cq'), 70);
      expect(matcher.scoreMatch('重庆要闻', 'chongqing'), 50);
      expect(matcher.scoreMatch('重庆要闻', 'chongq'), 50);

      expect(matcher.scoreMatch('都江堰水利工程', 'djy'), 70);
      expect(matcher.scoreMatch('都江堰水利工程', 'dujiangyan'), 50);

      expect(matcher.scoreMatch('乐山美食节', 'ls'), 70);
      expect(matcher.scoreMatch('乐山美食节', 'leshan'), 50);

      expect(matcher.scoreMatch('阆中古城', 'lz'), 70);
      expect(matcher.scoreMatch('阆中古城', 'langzhong'), 50);
    });

    test(
      'handles non-BMP emoji and CJK Extension B without surrogate errors',
      () {
        expect(matcher.scoreMatch('📺四川新闻𠀀联播', 'scxwlb'), 70);
        expect(matcher.scoreMatch('📺四川新闻𠀀联播', '新闻'), 80);
      },
    );
  });

  group('parseQuickJumpQuery', () {
    test('parses relative Chinese dates', () {
      final today = parseQuickJumpQuery('今天', now: referenceNow);
      expect(today.dateIntent?.isoDate, '2026-01-10');
      expect(today.dateIntent?.label, '今天');
      expect(today.keyword, isEmpty);

      final yesterday = parseQuickJumpQuery('昨天', now: referenceNow);
      expect(yesterday.dateIntent?.isoDate, '2026-01-09');
      expect(yesterday.dateIntent?.label, '昨天');

      final dayBefore = parseQuickJumpQuery('前天', now: referenceNow);
      expect(dayBefore.dateIntent?.isoDate, '2026-01-08');
      expect(dayBefore.dateIntent?.label, '前天');
    });

    test('parses full delimited, Chinese, and compact dates', () {
      for (final raw in <String>[
        '2025-10-01',
        '2025/10/1',
        '2025.10.01',
        '2025年10月1日',
        '20251001',
      ]) {
        final parsed = parseQuickJumpQuery(raw, now: referenceNow);
        expect(
          parsed.dateIntent?.isoDate,
          '2025-10-01',
          reason: 'failed for $raw',
        );
        expect(parsed.keyword, isEmpty, reason: 'unexpected keyword for $raw');
      }
    });

    test(
      'parses month-day tokens and rolls future month-days back one year',
      () {
        final futureDash = parseQuickJumpQuery('10-1', now: referenceNow);
        expect(futureDash.dateIntent?.isoDate, '2025-10-01');

        final futureChinese = parseQuickJumpQuery('10月1日', now: referenceNow);
        expect(futureChinese.dateIntent?.isoDate, '2025-10-01');

        final currentMonthPast = parseQuickJumpQuery('1-5', now: referenceNow);
        expect(currentMonthPast.dateIntent?.isoDate, '2026-01-05');

        final leapFallback = parseQuickJumpQuery('2月29日', now: referenceNow);
        expect(leapFallback.dateIntent?.isoDate, '2024-02-29');
      },
    );

    test(
      'rejects impossible dates, mixed delimiters, and long numeric IDs',
      () {
        for (final raw in <String>[
          '2025-02-30',
          '2025-02-29',
          '2025-10/01',
          '20250230',
          '1999-12-31',
          '1916834567890123456',
        ]) {
          final parsed = parseQuickJumpQuery(raw, now: referenceNow);
          expect(parsed.dateIntent, isNull, reason: 'should reject $raw');
          expect(parsed.keyword, raw);
        }
      },
    );

    test(
      'extracts date intent while preserving combined programme keyword',
      () {
        final parsed = parseQuickJumpQuery('xwlb 20251001', now: referenceNow);
        expect(parsed.dateIntent?.isoDate, '2025-10-01');
        expect(parsed.keyword, 'xwlb');
      },
    );
  });

  group('QuickJumpEngine', () {
    test(
      'zero-query returns programmes (max 6, pinned first), saved (max 3), and deduped history (max 3)',
      () {
        final result = engine.search(
          rawQuery: '   ',
          programmes: programmes,
          pinnedProgrammeIds: const ['p4', 'p2'],
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
          now: referenceNow,
        );

        expect(result.groups.map((g) => g.kind), [
          QuickJumpGroupKind.programme,
          QuickJumpGroupKind.saved,
          QuickJumpGroupKind.history,
        ]);

        final programmeGroup = result.groups[0];
        expect(programmeGroup.title, '节目');
        expect(programmeGroup.items, hasLength(6));
        // Pinned programmes come first in exact pin order (`['p4', 'p2']`).
        expect(programmeGroup.items[0].title, '四川观察');
        expect(programmeGroup.items[0].badge, '置顶');
        expect(programmeGroup.items[1].title, '早安四川');
        expect(programmeGroup.items[1].badge, '置顶');
        expect(programmeGroup.items[2].title, '四川新闻联播');
        expect(programmeGroup.items[2].badge, isNull);

        final savedGroup = result.groups[1];
        expect(savedGroup.title, '我的收藏');
        expect(savedGroup.items.map((item) => item.id), [
          'saved:c1',
          'saved:c2',
          'saved:c3',
        ]);

        final historyGroup = result.groups[2];
        expect(historyGroup.title, '最近观看');
        // `c1` is already present in 我的收藏, so history skips `c1` and caps at 3.
        expect(historyGroup.items.map((item) => item.id), [
          'history:h2',
          'history:h3',
          'history:h4',
        ]);
        expect(historyGroup.items[0].badge, '已看完');
        expect(historyGroup.items[1].badge, isNull);
        expect(historyGroup.items[2].badge, '剩 01:00');
      },
    );

    test('combined keyword and date query returns 日期直达 followed by 节目', () {
      final result = engine.search(
        rawQuery: 'xwlb 20251001',
        programmes: programmes,
        pinnedProgrammeIds: const [],
        savedVideos: savedVideos,
        watchHistory: watchHistory,
        cachedClips: cachedClips,
        now: referenceNow,
      );

      expect(result.groups.map((g) => g.kind), [
        QuickJumpGroupKind.dateJump,
        QuickJumpGroupKind.programme,
      ]);
      expect(result.groups[0].title, '日期直达');
      expect(result.groups[0].items.first.title, '四川新闻联播 · 2025-10-01');
      expect(
        result.groups[0].items.first.action,
        const OpenDateAction(
          programmeId: 'p1',
          programmeName: '四川新闻联播',
          isoDate: '2025-10-01',
        ),
      );
      expect(result.groups[1].title, '节目');
      expect(result.groups[1].items.first.title, '四川新闻联播');
    });

    test(
      'pure date query returns up to 4 日期直达 items preserving exact pin order',
      () {
        final result = engine.search(
          rawQuery: '昨天',
          programmes: programmes,
          pinnedProgrammeIds: const ['p4', 'p2'],
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
          now: referenceNow,
        );

        expect(result.groups.single.kind, QuickJumpGroupKind.dateJump);
        expect(result.groups.single.items, hasLength(4));
        expect(result.groups.single.items[0].title, '四川观察 · 2026-01-09');
        expect(result.groups.single.items[0].subtitle, '昨天');
        expect(result.groups.single.items[1].title, '早安四川 · 2026-01-09');
        expect(result.groups.single.items[2].title, '四川新闻联播 · 2026-01-09');
        expect(result.groups.single.items[3].title, '超安逸 · 2026-01-09');
      },
    );

    test(
      'scans past out-of-range date token and resolves trailing relative date',
      () {
        final parsed = parseQuickJumpQuery('1999-01-01 昨天', now: referenceNow);
        expect(parsed.dateIntent?.isoDate, '2026-01-09');
        expect(parsed.dateIntent?.label, '昨天');
        expect(parsed.keyword, '1999-01-01');
      },
    );

    test(
      'marks near-finished history items as 已看完 and never emits 剩 00:00',
      () {
        final result = engine.search(
          rawQuery: '尾声测试',
          programmes: programmes,
          pinnedProgrammeIds: const [],
          savedVideos: const [],
          watchHistory: const <WatchHistoryEntry>[
            WatchHistoryEntry(
              programmeId: 'p1',
              programmeName: '四川新闻联播',
              dateId: 'd1',
              broadcastDate: '2026-01-10',
              contentId: 'near-end-96',
              title: '尾声测试九十六',
              coverUrl: null,
              positionMs: 96000,
              durationMs: 100000,
              updatedAtEpochMs: 2000,
            ),
            WatchHistoryEntry(
              programmeId: 'p1',
              programmeName: '四川新闻联播',
              dateId: 'd1',
              broadcastDate: '2026-01-10',
              contentId: 'sub-second-left',
              title: '尾声测试不足一秒',
              coverUrl: null,
              positionMs: 99500,
              durationMs: 100000,
              updatedAtEpochMs: 1000,
            ),
          ],
          cachedClips: const [],
          now: referenceNow,
        );

        final badges = result.groups.single.items.map((i) => i.badge).toList();
        expect(badges, equals(<String>['已看完', '已看完']));
      },
    );

    test(
      'keyword query ranks 节目 -> 我的收藏 (max 4) -> 观看历史 -> 最新播出 and deduplicates by contentId',
      () {
        final result = engine.search(
          rawQuery: '四川',
          programmes: programmes,
          pinnedProgrammeIds: const [],
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
          now: referenceNow,
        );

        expect(result.groups.map((g) => g.kind), [
          QuickJumpGroupKind.programme,
          QuickJumpGroupKind.saved,
          QuickJumpGroupKind.history,
          QuickJumpGroupKind.latestClip,
        ]);

        final savedGroup = result.groups[1];
        expect(savedGroup.title, '我的收藏');
        expect(savedGroup.items.length, 4);

        final historyGroup = result.groups[2];
        expect(historyGroup.title, '观看历史');
        // `c1` matched in 我的收藏 so it must not reappear in 观看历史.
        expect(
          historyGroup.items.map((item) => item.id),
          isNot(contains('history:c1')),
        );
        expect(
          historyGroup.items.map((item) => item.id),
          containsAll(['history:h2', 'history:h3', 'history:h4']),
        );

        final latestGroup = result.groups[3];
        expect(latestGroup.title, '最新播出');
        // `c1` and `h2` already appeared in higher-priority groups; playable clip ranks ahead of unplayable.
        expect(latestGroup.items.map((item) => item.id), [
          'cached-clip:p1:d1:clip-playable',
          'cached-clip:p1:d1:clip-unplayable',
        ]);
        expect(latestGroup.items[0].playable, isTrue);
        expect(latestGroup.items[1].playable, isFalse);
        expect(latestGroup.items[1].badge, '暂无视频');
      },
    );

    test(
      'polyphone keyword finds 重庆 headline in saved videos and programmes via pinyin',
      () {
        final cqResult = engine.search(
          rawQuery: 'cq',
          programmes: programmes,
          pinnedProgrammeIds: const [],
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
          now: referenceNow,
        );

        expect(cqResult.groups.single.kind, QuickJumpGroupKind.saved);
        expect(cqResult.groups.single.items.single.title, '重庆与四川协同发展新进展');

        final chongqingResult = engine.search(
          rawQuery: 'chongqing',
          programmes: programmes,
          pinnedProgrammeIds: const [],
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
          now: referenceNow,
        );

        expect(chongqingResult.groups.single.kind, QuickJumpGroupKind.saved);
        expect(
          chongqingResult.groups.single.items.single.title,
          '重庆与四川协同发展新进展',
        );

        final scxwlbResult = engine.search(
          rawQuery: 'scxwlb',
          programmes: programmes,
          pinnedProgrammeIds: const [],
          savedVideos: savedVideos,
          watchHistory: watchHistory,
          cachedClips: cachedClips,
          now: referenceNow,
        );

        expect(scxwlbResult.groups.first.kind, QuickJumpGroupKind.programme);
        expect(scxwlbResult.groups.first.items.single.title, '四川新闻联播');
      },
    );
  });
}
