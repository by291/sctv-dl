import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/model/model.dart';

typedef _AdapterHandler =
    Future<ResponseBody> Function(
      RequestOptions options,
      Stream<Uint8List>? requestStream,
      Future<void>? cancelFuture,
    );

final class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final _AdapterHandler _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return _handler(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(
  String body, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) {
  return ResponseBody.fromString(
    body,
    statusCode,
    headers:
        headers ??
        const <String, List<String>>{
          Headers.contentTypeHeader: <String>[
            'application/json; charset=utf-8',
          ],
        },
  );
}

void main() {
  group('buildTrustedRefererHeaders', () {
    test('returns Referer header strictly for trusted SCTV media URLs', () {
      expect(
        buildTrustedRefererHeaders('https://fscgc.scgchc.com/video.mp4'),
        const <String, String>{'Referer': sctvRefererOrigin},
      );
      expect(
        buildTrustedRefererHeaders('http://h264.sctv-tf.com/2017/legacy.mp4'),
        const <String, String>{'Referer': sctvRefererOrigin},
      );
      expect(
        buildTrustedRefererHeaders('https://kscgc.scgchc.com/sctv/cover.jpg'),
        const <String, String>{'Referer': sctvRefererOrigin},
      );
    });

    test('returns empty map for untrusted, spoofed, or malformed URLs', () {
      const untrustedUrls = <String>[
        'https://example.com/video.mp4',
        'https://evil.scgchc.com.attacker.com/video.mp4',
        'https://fscgc.scgchc.com:8443/video.mp4',
        'https://user@fscgc.scgchc.com/video.mp4',
        'not-a-url',
        '',
      ];

      for (final url in untrustedUrls) {
        expect(
          buildTrustedRefererHeaders(url),
          isEmpty,
          reason: 'Expected empty headers for "$url"',
        );
      }
    });
  });

  group('createSctvMetadataDio', () {
    test(
      'configures timeouts, disabled redirects, and 2xx status validation',
      () {
        final dio = createSctvMetadataDio();

        expect(dio.options.connectTimeout, const Duration(seconds: 15));
        expect(dio.options.receiveTimeout, const Duration(seconds: 20));
        expect(dio.options.followRedirects, isFalse);
        expect(dio.options.maxRedirects, 0);

        final validateStatus = dio.options.validateStatus;
        expect(validateStatus(200), isTrue);
        expect(validateStatus(299), isTrue);
        expect(validateStatus(199), isFalse);
        expect(validateStatus(301), isFalse);
        expect(validateStatus(302), isFalse);
        expect(validateStatus(404), isFalse);
        expect(validateStatus(500), isFalse);
        expect(validateStatus(null), isFalse);
      },
    );

    test(
      'attaches Referer for fscgc.scgchc.com and omits it for example.com',
      () async {
        final adapter = _FakeHttpClientAdapter(
          (options, _, _) async => _jsonResponse('{"ok":true}'),
        );
        final dio = createSctvMetadataDio(adapter: adapter);

        await dio.get<String>(
          'https://fscgc.scgchc.com/media.mp4',
          options: Options(
            headers: <String, Object?>{'referer': 'https://old.example/'},
          ),
        );
        await dio.get<String>(
          'https://example.com/media.mp4',
          options: Options(
            headers: <String, Object?>{'Referer': sctvRefererOrigin},
          ),
        );

        expect(adapter.requests, hasLength(2));

        final trustedHeaders = adapter.requests[0].headers;
        final trustedRefererKeys = trustedHeaders.keys
            .where((k) => k.toLowerCase() == 'referer')
            .toList();
        expect(trustedRefererKeys, const <String>['Referer']);
        expect(trustedHeaders['Referer'], sctvRefererOrigin);

        final untrustedHeaders = adapter.requests[1].headers;
        final untrustedRefererKeys = untrustedHeaders.keys
            .where((k) => k.toLowerCase() == 'referer')
            .toList();
        expect(untrustedRefererKeys, isEmpty);
      },
    );

    test('rejects 302 redirect response without following', () async {
      final adapter = _FakeHttpClientAdapter(
        (options, _, _) async => _jsonResponse(
          '',
          statusCode: 302,
          headers: const <String, List<String>>{
            'location': <String>['https://evil.example/redirected'],
          },
        ),
      );
      final dio = createSctvMetadataDio(adapter: adapter);

      await expectLater(
        () => dio.get<String>(
          'https://gw.scgchc.com/app/v1/programs?page=0&size=100',
        ),
        throwsA(
          isA<DioException>()
              .having((e) => e.type, 'type', DioExceptionType.badResponse)
              .having((e) => e.response?.statusCode, 'statusCode', 302),
        ),
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('UpstreamProgrammeDataSource', () {
    test(
      'fetchProgrammes parses rs == 200 envelope and preserves 19-digit Snowflake IDs',
      () async {
        const fixture = '''
      {
        "rs": 200,
        "error": null,
        "data": {
          "records": [
            {
              "id": "1916834567890123456",
              "name": " 四川新闻联播 ",
              "cover": "/sctv/xwlb.jpg",
              "allowComment": true
            },
            {
              "id": "1916834567890123457",
              "name": "新闻现场",
              "cover": "https://evil.example/cover.jpg"
            }
          ],
          "total": 2,
          "size": 100,
          "current": 0,
          "pages": 1
        }
      }
      ''';
        final adapter = _FakeHttpClientAdapter(
          (_, _, _) async => _jsonResponse(fixture),
        );
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        final programmes = await dataSource.fetchProgrammes();

        expect(adapter.requests, hasLength(1));
        expect(
          adapter.requests.single.uri.toString(),
          'https://gw.scgchc.com/app/v1/programs?page=0&size=100',
        );
        expect(adapter.requests.single.headers['Referer'], sctvRefererOrigin);
        expect(adapter.requests.single.headers['Accept'], 'application/json');
        expect(programmes, const <Programme>[
          Programme(
            id: '1916834567890123456',
            name: '四川新闻联播',
            coverUrl: 'https://kscgc.scgchc.com/sctv/xwlb.jpg',
          ),
          Programme(id: '1916834567890123457', name: '新闻现场', coverUrl: null),
        ]);
      },
    );

    test(
      'fetchDates preserves duplicate calendar dates with distinct Snowflake IDs',
      () async {
        const fixture = '''
      {
        "rs": 200,
        "data": [
          { "id": "1916834567890123001", "date": "2026-12-25" },
          { "id": "1916834567890123002", "date": "2026-12-25" },
          { "id": "1916834567890122999", "date": "2026-12-24" }
        ]
      }
      ''';
        final adapter = _FakeHttpClientAdapter(
          (_, _, _) async => _jsonResponse(fixture),
        );
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        final dates = await dataSource.fetchDates('1916834567890123456');

        expect(
          adapter.requests.single.uri.toString(),
          'https://gw.scgchc.com/app/v1/programs/1916834567890123456/dates/list',
        );
        expect(dates, const <BroadcastDate>[
          BroadcastDate(id: '1916834567890123001', date: '2026-12-25'),
          BroadcastDate(id: '1916834567890123002', date: '2026-12-25'),
          BroadcastDate(id: '1916834567890122999', date: '2026-12-24'),
        ]);
      },
    );

    test('fetchDates rejects invalid entity IDs and non-ISO dates', () async {
      final adapter = _FakeHttpClientAdapter(
        (_, _, _) async =>
            _jsonResponse('{"rs":200,"data":[{"id":"1","date":"2026/12/25"}]}'),
      );
      final dataSource = UpstreamProgrammeDataSource(
        createSctvMetadataDio(adapter: adapter),
      );

      await expectLater(
        () => dataSource.fetchDates('../escape'),
        throwsA(isA<MalformedFailure>()),
      );
      expect(adapter.requests, isEmpty);

      await expectLater(
        () => dataSource.fetchDates('1916834567890123456'),
        throwsA(isA<MalformedFailure>()),
      );
      expect(adapter.requests, hasLength(1));
    });

    test(
      'fetchContents degrades untrusted video items without failing siblings',
      () async {
        const fixture = '''
      {
        "rs": 200,
        "data": [
          {
            "id": "2000000000000000001",
            "title": " 有效原画与标清 ",
            "cover": "/sctv/ep1.jpg",
            "video": "https://fscgc.scgchc.com/ep1.mp4",
            "videoStandard": "https://fscgc.scgchc.com/ep1_sd.mp4",
            "pubTime": " 2026-12-25 18:30:00 "
          },
          {
            "id": "2000000000000000002",
            "title": "不可信视频域名",
            "cover": "https://kscgc.scgchc.com/ep2.jpg",
            "video": "https://evil.example/ep2.mp4",
            "videoStandard": "https://evil.example/ep2_sd.mp4",
            "pubTime": "   "
          },
          {
            "id": "2000000000000000003",
            "title": "2017历史归档",
            "video": "http://h264.sctv-tf.com/2017/ep3.mp4",
            "videoStandard": "https://evil.example/ep3_sd.mp4"
          }
        ]
      }
      ''';
        final adapter = _FakeHttpClientAdapter(
          (_, _, _) async => _jsonResponse(fixture),
        );
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        final contents = await dataSource.fetchContents(
          '1916834567890123456',
          '1916834567890123001',
        );

        expect(
          adapter.requests.single.uri.toString(),
          'https://gw.scgchc.com/app/v1/programs/1916834567890123456/dates/1916834567890123001/contents/list',
        );
        expect(contents, const <ProgrammeContent>[
          ProgrammeContent(
            id: '2000000000000000001',
            title: '有效原画与标清',
            coverUrl: 'https://kscgc.scgchc.com/sctv/ep1.jpg',
            videoUrl: 'https://fscgc.scgchc.com/ep1.mp4',
            standardVideoUrl: 'https://fscgc.scgchc.com/ep1_sd.mp4',
            pubTime: '2026-12-25 18:30:00',
            playable: true,
          ),
          ProgrammeContent(
            id: '2000000000000000002',
            title: '不可信视频域名',
            coverUrl: 'https://kscgc.scgchc.com/ep2.jpg',
            videoUrl: null,
            standardVideoUrl: null,
            pubTime: null,
            playable: false,
          ),
          ProgrammeContent(
            id: '2000000000000000003',
            title: '2017历史归档',
            coverUrl: null,
            videoUrl: 'http://h264.sctv-tf.com/2017/ep3.mp4',
            standardVideoUrl: null,
            pubTime: null,
            playable: true,
          ),
        ]);
      },
    );

    test(
      'rs != 200 throws BusinessFailure with upstream message or default fallback',
      () async {
        var callIndex = 0;
        final adapter = _FakeHttpClientAdapter((_, _, _) async {
          callIndex++;
          if (callIndex == 1) {
            return _jsonResponse('{"rs":500,"error":" 服务繁忙 "}');
          }
          return _jsonResponse('{"rs":403,"error":"   "}');
        });
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(
            isA<BusinessFailure>()
                .having((e) => e.code, 'code', 500)
                .having((e) => e.message, 'message', '服务繁忙'),
          ),
        );

        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(
            isA<BusinessFailure>()
                .having((e) => e.code, 'code', 403)
                .having((e) => e.message, 'message', '节目服务暂时不可用'),
          ),
        );
      },
    );

    test(
      'invalid JSON, invalid UTF-8, string rs, and missing data throw MalformedFailure',
      () async {
        final responses = <ResponseBody Function()>[
          () => _jsonResponse('{not-json'),
          () => ResponseBody.fromBytes(const <int>[0xFF, 0xFE], 200),
          () => _jsonResponse('{"rs":"200","data":[]}'),
          () => _jsonResponse('{"rs":200}'),
        ];
        var index = 0;
        final adapter = _FakeHttpClientAdapter(
          (_, _, _) async => responses[index++](),
        );
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        for (var i = 0; i < responses.length; i++) {
          await expectLater(
            dataSource.fetchProgrammes,
            throwsA(isA<MalformedFailure>()),
            reason: 'Expected MalformedFailure for case $i',
          );
        }
      },
    );

    test(
      'timeout and network errors map to TimeoutFailure and NetworkFailure',
      () async {
        var callIndex = 0;
        final adapter = _FakeHttpClientAdapter((options, _, _) async {
          callIndex++;
          if (callIndex == 1) {
            throw DioException.receiveTimeout(
              timeout: const Duration(seconds: 20),
              requestOptions: options,
            );
          }
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'Socket closed',
          );
        });
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(isA<TimeoutFailure>()),
        );
        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(isA<NetworkFailure>()),
        );
      },
    );

    test(
      '302 redirect and 500 HTTP responses throw HttpFailure without following',
      () async {
        var callIndex = 0;
        final adapter = _FakeHttpClientAdapter((_, _, _) async {
          callIndex++;
          if (callIndex == 1) {
            return _jsonResponse(
              '',
              statusCode: 302,
              headers: const <String, List<String>>{
                'location': <String>['https://evil.example/'],
              },
            );
          }
          return _jsonResponse('error', statusCode: 500);
        });
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(
            isA<HttpFailure>()
                .having((e) => e.statusCode, 'statusCode', 302)
                .having((e) => e.message, 'message', '上游返回了不允许的重定向'),
          ),
        );
        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(
            isA<HttpFailure>().having((e) => e.statusCode, 'statusCode', 500),
          ),
        );
        expect(adapter.requests, hasLength(2));
      },
    );

    test(
      'aborts when declared Content-Length exceeds 2 MiB before reading body',
      () async {
        var canceled = false;
        var closed = false;
        final controller = StreamController<Uint8List>(
          onCancel: () {
            canceled = true;
          },
        );

        final adapter = _FakeHttpClientAdapter(
          (_, _, _) async => ResponseBody(
            controller.stream,
            200,
            onClose: () {
              closed = true;
            },
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
              Headers.contentLengthHeader: <String>[
                '${sctvMaxMetadataBytes + 1}',
              ],
            },
          ),
        );
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(isA<MalformedFailure>()),
        );
        await pumpEventQueue();
        expect(closed, isTrue);
        expect(canceled, isTrue);
        await controller.close();
      },
    );

    test(
      'aborts chunked stream without Content-Length exceeding 2 MiB',
      () async {
        const chunkSize = 512 * 1024;
        final chunk = Uint8List(chunkSize);
        var chunksEmitted = 0;
        var canceled = false;

        late final StreamController<Uint8List> controller;
        controller = StreamController<Uint8List>(
          onCancel: () {
            canceled = true;
          },
        );

        final adapter = _FakeHttpClientAdapter((_, _, _) async {
          // Emit 5 chunks (2.5 MiB total) without Content-Length.
          scheduleMicrotask(() {
            for (var i = 0; i < 5; i++) {
              if (canceled || controller.isClosed) {
                break;
              }
              chunksEmitted++;
              controller.add(chunk);
            }
            if (!controller.isClosed) {
              unawaited(controller.close());
            }
          });
          return ResponseBody(
            controller.stream,
            200,
            headers: const <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        });
        final dataSource = UpstreamProgrammeDataSource(
          createSctvMetadataDio(adapter: adapter),
        );

        await expectLater(
          dataSource.fetchProgrammes,
          throwsA(isA<MalformedFailure>()),
        );
        expect(canceled, isTrue);
        expect(chunksEmitted, lessThanOrEqualTo(5));
      },
    );

    test('allows valid JSON response of exact 2 MiB size', () async {
      const prefix = '{"rs":200,"data":[]}';
      final paddingLength = sctvMaxMetadataBytes - utf8.encode(prefix).length;
      final exactBody = '$prefix${' ' * paddingLength}';

      final adapter = _FakeHttpClientAdapter(
        (_, _, _) async => ResponseBody(
          Stream<Uint8List>.value(Uint8List.fromList(utf8.encode(exactBody))),
          200,
          headers: const <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        ),
      );
      final dataSource = UpstreamProgrammeDataSource(
        createSctvMetadataDio(adapter: adapter),
      );

      final dates = await dataSource.fetchDates('1916834567890123456');
      expect(dates, isEmpty);
    });

    test(
      'marks ProgrammeContent playable when only standardVideoUrl is valid',
      () async {
        const body =
            '{"rs":200,"data":[{"id":"c1","title":"标清片源","cover":null,"video":"https://evil.example.com/bad.mp4","videoStandard":"https://fscgc.scgchc.com/sctv/sd.mp4","pubTime":"2026-12-25 19:00:00"}]}';
        final adapter = _FakeHttpClientAdapter(
          (_, _, _) async => ResponseBody(
            Stream<Uint8List>.value(Uint8List.fromList(utf8.encode(body))),
            200,
            headers: const <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          ),
        );
        final dataSource = UpstreamProgrammeDataSource(
          createSctvDio(adapter: adapter),
        );

        final contents = await dataSource.fetchContents('p1', 'd1');
        expect(contents, hasLength(1));
        expect(contents.single.videoUrl, isNull);
        expect(
          contents.single.standardVideoUrl,
          'https://fscgc.scgchc.com/sctv/sd.mp4',
        );
        expect(contents.single.playable, isTrue);
      },
    );
  });
}
