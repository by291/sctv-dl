import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({required this.handler});

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('SctvDioImageFileService', () {
    test('rejects 302 redirects without following', () async {
      final adapter = _RecordingAdapter(
        handler: (_) => ResponseBody.fromString(
          '',
          302,
          headers: <String, List<String>>{
            'location': <String>['https://evil.example/image.jpg'],
          },
        ),
      );
      final service = SctvDioImageFileService(
        dio: createSctvImageDio(adapter: adapter),
      );

      await expectLater(
        () => service.get('https://fscgc.scgchc.com/poster.jpg'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.followRedirects, isFalse);
      expect(adapter.requests.single.maxRedirects, 0);
    });

    test(
      'attaches Referer only for trusted hosts and strips caller Referer on untrusted hosts',
      () async {
        final adapter = _RecordingAdapter(
          handler: (options) => ResponseBody.fromBytes(
            Uint8List.fromList(<int>[1, 2, 3, 4]),
            200,
            headers: <String, List<String>>{
              if (options.uri.path.endsWith('.jpg'))
                'content-type': <String>['image/jpeg'],
              'content-length': <String>['4'],
            },
          ),
        );
        final service = SctvDioImageFileService(
          dio: createSctvImageDio(adapter: adapter),
        );

        final trustedResponse = await service.get(
          'https://fscgc.scgchc.com/poster.jpg',
          headers: const <String, String>{'referer': 'https://spoof.example/'},
        );
        expect(trustedResponse.statusCode, 200);
        expect(trustedResponse.contentLength, 4);
        expect(trustedResponse.fileExtension, '.jpg');
        expect(adapter.requests.last.headers['Referer'], sctvRefererOrigin);
        expect(
          adapter.requests.last.headers.keys.where(
            (k) => k.toLowerCase() == 'referer',
          ),
          hasLength(1),
        );

        final sctvTfResponse = await service.get(
          'http://h264.sctv-tf.com/legacy.png',
        );
        expect(sctvTfResponse.fileExtension, '.png');
        expect(adapter.requests.last.headers['Referer'], sctvRefererOrigin);

        await service.get(
          'https://untrusted.example.com/poster.jpg',
          headers: const <String, String>{'ReFeReR': 'https://spoof.example/'},
        );
        expect(
          adapter.requests.last.headers.keys.where(
            (k) => k.toLowerCase() == 'referer',
          ),
          isEmpty,
        );
      },
    );
  });

  group('SctvPosterImage', () {
    testWidgets(
      'renders deterministic studio-gradient fallback for null and invalid URLs',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: SctvTheme.dark(),
            home: const Scaffold(
              body: Column(
                children: <Widget>[
                  SizedBox(
                    width: 160,
                    height: 90,
                    child: SctvPosterImage(
                      imageUrl: null,
                      fallbackSeed: 'prog-1',
                      fallbackLabel: '四川新闻联播',
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    height: 90,
                    child: SctvPosterImage(
                      imageUrl: 'https://evil.example/cover.jpg',
                      fallbackSeed: 'prog-1',
                      fallbackLabel: '四川新闻联播',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        final fallbacks = find.byKey(
          const ValueKey<String>('sctv-poster-fallback'),
        );
        expect(fallbacks, findsNWidgets(2));
        expect(find.text('四川新闻联播'), findsNWidgets(2));

        final containers = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: fallbacks,
                matching: find.byType(DecoratedBox),
              ),
            )
            .toList();
        final firstGradient =
            (containers[0].decoration as BoxDecoration).gradient!
                as LinearGradient;
        final secondGradient =
            (containers[1].decoration as BoxDecoration).gradient!
                as LinearGradient;
        expect(firstGradient.colors, equals(secondGradient.colors));
      },
    );

    testWidgets(
      'fallback avoids vertical overflow on compact 16:9 thumbnails',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: SctvTheme.dark(),
            home: const Scaffold(
              body: Column(
                children: <Widget>[
                  SizedBox(
                    width: 80,
                    height: 45,
                    child: SctvPosterImage(
                      imageUrl: null,
                      fallbackSeed: 'compact-80',
                      fallbackLabel: '四川新闻联播',
                    ),
                  ),
                  SizedBox(
                    width: 96,
                    height: 54,
                    child: SctvPosterImage(
                      imageUrl: null,
                      fallbackSeed: 'compact-96',
                      fallbackLabel: '四川新闻联播',
                    ),
                  ),
                  SizedBox(
                    width: 112,
                    height: 63,
                    child: SctvPosterImage(
                      imageUrl: null,
                      fallbackSeed: 'compact-112',
                      fallbackLabel: '四川新闻联播',
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    height: 90,
                    child: SctvPosterImage(
                      imageUrl: null,
                      fallbackSeed: 'regular-160',
                      fallbackLabel: '四川新闻联播',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey<String>('sctv-poster-fallback')),
          findsNWidgets(4),
        );
        // Only the standard 160x90 poster renders the label; compact thumbnails
        // display the icon cleanly without overflowing.
        expect(find.text('四川新闻联播'), findsOneWidget);
      },
    );
  });

  group('Shared widgets', () {
    testWidgets('StateMessageView invokes action callback', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.light(),
          home: Scaffold(
            body: StateMessageView(
              icon: Icons.wifi_off_rounded,
              title: '加载失败',
              message: '请检查网络连接后重试',
              actionLabel: '重试',
              onAction: () => retried = true,
            ),
          ),
        ),
      );

      expect(find.text('加载失败'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(retried, isTrue);
    });

    testWidgets('ProgressOverlayBar clamps values to 0..1', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.dark(),
          home: const Scaffold(
            body: SizedBox(
              width: 200,
              child: ProgressOverlayBar(progress: 1.5),
            ),
          ),
        ),
      );

      final fractionallySized = tester.widget<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      );
      expect(fractionallySized.widthFactor, 1.0);
    });

    test(
      'SctvPosterImage.resolveMemCacheWidth scales by DPR and clamps bounds',
      () {
        expect(
          SctvPosterImage.resolveMemCacheWidth(
            logicalWidth: 104,
            devicePixelRatio: 3.0,
          ),
          312,
        );
        expect(
          SctvPosterImage.resolveMemCacheWidth(
            logicalWidth: 180,
            devicePixelRatio: 3.0,
            maxWidth: 480,
          ),
          480,
        );
        expect(
          SctvPosterImage.resolveMemCacheWidth(
            logicalWidth: 10,
            devicePixelRatio: 1.0,
          ),
          64,
        );
      },
    );

    testWidgets(
      'ShimmerSkeleton shares a single global ticker and stops when TickerMode is disabled or unmounted',
      (tester) async {
        final tickerEnabled = ValueNotifier<bool>(true);
        addTearDown(tickerEnabled.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: SctvTheme.dark(),
            home: ValueListenableBuilder<bool>(
              valueListenable: tickerEnabled,
              builder: (context, enabled, _) => TickerMode(
                enabled: enabled,
                child: const Column(
                  children: <Widget>[
                    ShimmerSkeleton(width: 120, height: 60),
                    ShimmerSkeleton(width: 120, height: 60),
                    ShimmerSkeleton(width: 120, height: 60),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(debugIsSharedShimmerTickerActive, isTrue);

        // Hiding the subtree (e.g. inactive IndexedStack tab) stops the shared ticker.
        tickerEnabled.value = false;
        await tester.pump();
        expect(debugIsSharedShimmerTickerActive, isFalse);

        // Restoring visibility resumes it, and unmounting tears it down cleanly.
        tickerEnabled.value = true;
        await tester.pump();
        expect(debugIsSharedShimmerTickerActive, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(debugIsSharedShimmerTickerActive, isFalse);
      },
    );
  });
}
