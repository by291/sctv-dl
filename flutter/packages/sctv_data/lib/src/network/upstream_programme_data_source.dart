import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sctv_domain/sctv_domain.dart';

const String _defaultUpstreamErrorMessage = '节目服务暂时不可用';
const String _acceptHeaderName = 'Accept';
const String _jsonMediaType = 'application/json';
const double _successEnvelopeCode = 200.0;

final RegExp _isoDatePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final RegExp _contentLengthPattern = RegExp(r'^\d+$');

/// Direct-connect upstream metadata client for `gw.scgchc.com`.
///
/// Enforces strict safety invariants matching the web and Android clients:
/// - Entity IDs are validated via [validateEntityId] before URL interpolation.
/// - Redirect (`3xx`) and non-2xx responses fail explicitly with [HttpFailure].
/// - Bodies use [ResponseType.stream] with both a `Content-Length` pre-check
///   and a streaming byte cap ([maxBodyBytes], defaulting to 2 MiB) before
///   strict UTF-8 and JSON decoding.
/// - Dirty video URLs inside `contents/list` degrade individually to
///   `videoUrl = null, playable = false` without failing sibling items.
class UpstreamProgrammeDataSource {
  final Dio _dio;
  final String _origin;
  final int _maxBodyBytes;

  /// Creates an [UpstreamProgrammeDataSource] backed by [_dio].
  ///
  /// [origin] defaults to [sctvApiOrigin] and [maxBodyBytes] defaults to
  /// [sctvMaxMetadataBytes] (2 MiB).
  UpstreamProgrammeDataSource(
    this._dio, {
    String origin = sctvApiOrigin,
    int maxBodyBytes = sctvMaxMetadataBytes,
  })  : _origin = origin.endsWith('/')
            ? origin.substring(0, origin.length - 1)
            : origin,
        _maxBodyBytes = maxBodyBytes {
    if (maxBodyBytes < 1) {
      throw ArgumentError.value(
        maxBodyBytes,
        'maxBodyBytes',
        'must be at least 1',
      );
    }
  }

  /// Fetches and normalizes the programme catalogue (`page=0&size=100`).
  Future<List<Programme>> fetchProgrammes() async {
    final payload = await _requestJson('$_origin/app/v1/programs?page=0&size=100');
    return _parseProgrammes(_parseEnvelope(payload));
  }

  /// Fetches and normalizes broadcast dates for [programmeId] in upstream order.
  ///
  /// Duplicate calendar dates carrying distinct edition IDs are preserved.
  Future<List<BroadcastDate>> fetchDates(String programmeId) async {
    _requireValidPathId(programmeId, '节目 ID 格式无效');
    final payload =
        await _requestJson('$_origin/app/v1/programs/$programmeId/dates/list');
    return _parseDates(_parseEnvelope(payload));
  }

  /// Fetches and normalizes clips/episodes for [programmeId] and [dateId].
  Future<List<ProgrammeContent>> fetchContents(
    String programmeId,
    String dateId,
  ) async {
    _requireValidPathId(programmeId, '节目 ID 格式无效');
    _requireValidPathId(dateId, '日期 ID 格式无效');
    final payload = await _requestJson(
      '$_origin/app/v1/programs/$programmeId/dates/$dateId/contents/list',
    );
    return _parseContents(_parseEnvelope(payload));
  }

  Future<Object?> _requestJson(String url) async {
    final cancelToken = CancelToken();
    final Response<ResponseBody> response;

    try {
      response = await _dio.get<ResponseBody>(
        url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: const <String, Object?>{_acceptHeaderName: _jsonMediaType},
        ),
      );
    } on ProgrammeFailure {
      rethrow;
    } on DioException catch (error) {
      _cancelErrorBodyQuietly(error.response?.data);
      throw _mapDioException(error);
    } on TimeoutException catch (error) {
      throw TimeoutFailure(message: '上游请求超时', cause: error);
    }

    _validateStatusCode(response.statusCode);

    final body = response.data;
    if (body == null) {
      throw const MalformedFailure(message: '上游响应缺少数据体');
    }

    _assertDeclaredContentLengthWithinLimit(response.headers, cancelToken);
    final rawBytes = await _readBodyWithinLimit(body.stream, cancelToken);
    final text = _decodeUtf8Strict(rawBytes);
    return _decodeJson(text);
  }

  void _validateStatusCode(int? statusCode) {
    if (statusCode == null) {
      throw const HttpFailure(message: '上游响应缺少状态码');
    }
    if (statusCode >= 300 && statusCode < 400) {
      throw HttpFailure(
        statusCode: statusCode,
        message: '上游返回了不允许的重定向',
      );
    }
    if (statusCode < 200 || statusCode >= 300) {
      throw HttpFailure(
        statusCode: statusCode,
        message: '上游请求失败（HTTP $statusCode）',
      );
    }
  }

  void _assertDeclaredContentLengthWithinLimit(
    Headers headers,
    CancelToken cancelToken,
  ) {
    final rawLength = headers.value(Headers.contentLengthHeader)?.trim();
    if (rawLength == null ||
        rawLength.isEmpty ||
        !_contentLengthPattern.hasMatch(rawLength)) {
      return;
    }

    final declaredBytes = int.tryParse(rawLength);
    if (declaredBytes == null || declaredBytes > _maxBodyBytes) {
      // Cancel via token so real sockets close without subscribing to the stream.
      cancelToken.cancel('Content-Length exceeded $_maxBodyBytes bytes');
      throw const MalformedFailure(message: '上游响应体积超过限制');
    }
  }

  Future<Uint8List> _readBodyWithinLimit(
    Stream<Uint8List> stream,
    CancelToken cancelToken,
  ) async {
    final builder = BytesBuilder(copy: false);
    var totalBytes = 0;

    try {
      await for (final chunk in stream) {
        totalBytes += chunk.length;
        if (totalBytes > _maxBodyBytes) {
          cancelToken.cancel('Response body exceeded $_maxBodyBytes bytes');
          throw const MalformedFailure(message: '上游响应体积超过限制');
        }
        builder.add(chunk);
      }
    } on ProgrammeFailure {
      rethrow;
    } on DioException catch (error) {
      throw _mapDioException(error);
    } on TimeoutException catch (error) {
      throw TimeoutFailure(message: '上游请求超时', cause: error);
    }

    return builder.takeBytes();
  }

  String _decodeUtf8Strict(Uint8List bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException catch (error) {
      throw MalformedFailure(
        message: '上游响应包含无效的 UTF-8 字节',
        cause: error,
      );
    }
  }

  Object? _decodeJson(String text) {
    try {
      return jsonDecode(text);
    } on FormatException catch (error) {
      throw MalformedFailure(
        message: '上游响应不是有效的 JSON',
        cause: error,
      );
    }
  }

  ProgrammeFailure _mapDioException(DioException error) {
    final nestedError = error.error;
    if (nestedError is ProgrammeFailure) {
      return nestedError;
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return TimeoutFailure(message: '上游请求超时', cause: error);
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        if (statusCode != null && statusCode >= 300 && statusCode < 400) {
          return HttpFailure(
            statusCode: statusCode,
            message: '上游返回了不允许的重定向',
            cause: error,
          );
        }
        return HttpFailure(
          statusCode: statusCode,
          message: statusCode != null
              ? '上游请求失败（HTTP $statusCode）'
              : '上游请求失败',
          cause: error,
        );
      case DioExceptionType.cancel:
        return NetworkFailure(message: '上游请求已取消', cause: error);
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        if (nestedError is TimeoutException) {
          return TimeoutFailure(message: '上游请求超时', cause: error);
        }
        return NetworkFailure(message: '上游网络连接失败', cause: error);
    }
  }

  void _cancelErrorBodyQuietly(Object? data) {
    if (data is ResponseBody) {
      unawaited(data.stream.listen((_) {}).cancel());
    }
  }

  Object? _parseEnvelope(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const MalformedFailure(message: '上游响应格式异常');
    }

    final rs = raw['rs'];
    if (rs is! num || !rs.isFinite) {
      throw const MalformedFailure(message: '上游响应格式异常');
    }

    final errorMessage = _parseOptionalErrorField(raw['error']);
    if (rs.toDouble() != _successEnvelopeCode) {
      final code = rs is int
          ? rs
          : (rs == rs.truncateToDouble() ? rs.toInt() : null);
      throw BusinessFailure(
        code: code,
        message: errorMessage ?? _defaultUpstreamErrorMessage,
      );
    }

    // Require an explicit `data` key so `{ "rs": 200 }` fails loudly while
    // valid empty collections (`{ "rs": 200, "data": [] }`) succeed.
    if (!raw.containsKey('data')) {
      throw const MalformedFailure(message: '上游响应缺少数据字段');
    }

    return raw['data'];
  }

  List<Programme> _parseProgrammes(Object? data) {
    const failureMessage = '节目列表数据格式异常';
    if (data is! Map<String, dynamic>) {
      throw const MalformedFailure(message: failureMessage);
    }

    final records = data['records'];
    if (records is! List<dynamic>) {
      throw const MalformedFailure(message: failureMessage);
    }

    final programmes = <Programme>[];
    for (final entry in records) {
      if (entry is! Map<String, dynamic>) {
        throw const MalformedFailure(message: failureMessage);
      }

      programmes.add(
        Programme(
          id: _requireValidEntityId(entry['id'], failureMessage),
          name: _requireNonBlankString(entry['name'], failureMessage),
          coverUrl: normalizeCoverUrl(_extractOptionalString(entry['cover'])),
        ),
      );
    }

    return List<Programme>.unmodifiable(programmes);
  }

  List<BroadcastDate> _parseDates(Object? data) {
    const failureMessage = '播出日期数据格式异常';
    if (data is! List<dynamic>) {
      throw const MalformedFailure(message: failureMessage);
    }

    final dates = <BroadcastDate>[];
    for (final entry in data) {
      if (entry is! Map<String, dynamic>) {
        throw const MalformedFailure(message: failureMessage);
      }

      final date = _requireExactString(entry['date'], failureMessage);
      if (!_isoDatePattern.hasMatch(date)) {
        throw const MalformedFailure(message: failureMessage);
      }

      dates.add(
        BroadcastDate(
          id: _requireValidEntityId(entry['id'], failureMessage),
          date: date,
        ),
      );
    }

    return List<BroadcastDate>.unmodifiable(dates);
  }

  List<ProgrammeContent> _parseContents(Object? data) {
    const failureMessage = '节目内容数据格式异常';
    if (data is! List<dynamic>) {
      throw const MalformedFailure(message: failureMessage);
    }

    final contents = <ProgrammeContent>[];
    for (final entry in data) {
      if (entry is! Map<String, dynamic>) {
        throw const MalformedFailure(message: failureMessage);
      }

      final videoUrl = _normalizeOptionalMediaUrl(entry['video']);
      final standardVideoUrl =
          _normalizeOptionalMediaUrl(entry['videoStandard']);

      contents.add(
        ProgrammeContent(
          id: _requireValidEntityId(entry['id'], failureMessage),
          title: _requireNonBlankString(entry['title'], failureMessage),
          coverUrl: normalizeCoverUrl(_extractOptionalString(entry['cover'])),
          videoUrl: videoUrl,
          standardVideoUrl: standardVideoUrl,
          pubTime: _extractOptionalTrimmedText(entry['pubTime']),
          playable: videoUrl != null,
        ),
      );
    }

    return List<ProgrammeContent>.unmodifiable(contents);
  }

  void _requireValidPathId(String id, String failureMessage) {
    if (!validateEntityId(id)) {
      throw MalformedFailure(message: failureMessage);
    }
  }

  String _requireValidEntityId(Object? value, String failureMessage) {
    final rawId = _requireExactString(value, failureMessage);
    if (!validateEntityId(rawId)) {
      throw MalformedFailure(message: failureMessage);
    }
    return rawId;
  }

  String _requireNonBlankString(Object? value, String failureMessage) {
    final trimmed = _requireExactString(value, failureMessage).trim();
    if (trimmed.isEmpty) {
      throw MalformedFailure(message: failureMessage);
    }
    return trimmed;
  }

  String _requireExactString(Object? value, String failureMessage) {
    if (value is! String) {
      throw MalformedFailure(message: failureMessage);
    }
    return value;
  }

  String? _parseOptionalErrorField(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw const MalformedFailure(message: '上游响应格式异常');
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _extractOptionalString(Object? value) =>
      value is String ? value : null;

  String? _extractOptionalTrimmedText(Object? value) {
    final raw = _extractOptionalString(value);
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _normalizeOptionalMediaUrl(Object? value) {
    final raw = _extractOptionalString(value);
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    return isTrustedMediaUrl(trimmed) ? trimmed : null;
  }
}
