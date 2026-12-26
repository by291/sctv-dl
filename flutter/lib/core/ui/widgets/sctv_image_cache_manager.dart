import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:sctv_mobile/core/model/model.dart';

const String _refererHeaderName = 'Referer';
const String _refererHeaderLower = 'referer';
const Duration _imageConnectTimeout = Duration(seconds: 15);
const Duration _imageReceiveTimeout = Duration(seconds: 20);
const Duration _defaultCacheAge = Duration(days: 7);

/// Creates a hardened [Dio] instance for fetching SCTV cover images.
///
/// Strictly disables redirects (`followRedirects: false`, `maxRedirects: 0`),
/// accepts only HTTP `200..299` responses, and attaches
/// [_TrustedImageRefererInterceptor] so `Referer` is sent exclusively to
/// verified SCTV hosts.
Dio createSctvImageDio({HttpClientAdapter? adapter}) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: _imageConnectTimeout,
      receiveTimeout: _imageReceiveTimeout,
      followRedirects: false,
      maxRedirects: 0,
      validateStatus: _isSuccessStatus,
    ),
  );

  dio.interceptors.add(const _TrustedImageRefererInterceptor());

  if (adapter != null) {
    dio.httpClientAdapter = adapter;
  }

  return dio;
}

/// Dio-backed [FileService] enforcing no-redirect and trusted-host `Referer`
/// rules for `cached_network_image`.
class SctvDioImageFileService extends FileService {
  /// Creates an [SctvDioImageFileService] backed by [dio] or a hardened default.
  SctvDioImageFileService({Dio? dio}) : _dio = dio ?? createSctvImageDio();

  final Dio _dio;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final sanitizedHeaders = _buildSanitizedHeaders(url, headers);

    final response = await _dio.get<ResponseBody>(
      url,
      options: Options(
        responseType: ResponseType.stream,
        followRedirects: false,
        maxRedirects: 0,
        validateStatus: _isSuccessStatus,
        headers: sanitizedHeaders,
      ),
    );

    final body = response.data;
    if (body == null) {
      throw DioException(
        requestOptions: response.requestOptions,
        response: response,
        message: 'Image response body was empty.',
      );
    }

    return _DioImageFileServiceResponse(
      response: response,
      body: body,
      uri: Uri.tryParse(url),
    );
  }
}

/// Shared disk cache manager for SCTV cover artwork using [SctvDioImageFileService].
///
/// Call `SctvImageCacheManager.instance.emptyCache()` from Settings to clear
/// cached cover images cleanly.
class SctvImageCacheManager extends CacheManager {
  SctvImageCacheManager._()
      : super(
          Config(
            cacheKey,
            stalePeriod: stalePeriod,
            maxNrOfCacheObjects: maxCacheObjects,
            fileService: SctvDioImageFileService(),
          ),
        );

  /// Disk cache directory and database identifier.
  static const String cacheKey = 'sctvImageCache';

  /// Maximum number of cached poster files retained on disk.
  static const int maxCacheObjects = 300;

  /// Maximum lifetime before cached poster files are considered stale.
  static const Duration stalePeriod = Duration(days: 7);

  /// Singleton cache manager used by [SctvPosterImage].
  static final SctvImageCacheManager instance = SctvImageCacheManager._();
}

final class _TrustedImageRefererInterceptor extends Interceptor {
  const _TrustedImageRefererInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Snapshot matching keys before removal to avoid Dio 5.11's
    // caseInsensitiveKeyMap.removeWhere type cast issue.
    final refererKeys = options.headers.keys
        .where((key) => key.toLowerCase() == _refererHeaderLower)
        .toList(growable: false);
    for (final key in refererKeys) {
      options.headers.remove(key);
    }

    final resolvedUrl = _tryResolveUri(options);
    if (resolvedUrl != null && isTrustedMediaUrl(resolvedUrl)) {
      options.headers[_refererHeaderName] = sctvRefererOrigin;
    }

    handler.next(options);
  }

  String? _tryResolveUri(RequestOptions options) {
    try {
      return options.uri.toString();
    } on FormatException {
      return null;
    }
  }
}

Map<String, String> _buildSanitizedHeaders(
  String url,
  Map<String, String>? callerHeaders,
) {
  final sanitized = <String, String>{};
  if (callerHeaders != null) {
    for (final entry in callerHeaders.entries) {
      if (entry.key.toLowerCase() != _refererHeaderLower) {
        sanitized[entry.key] = entry.value;
      }
    }
  }

  if (isTrustedMediaUrl(url)) {
    sanitized[_refererHeaderName] = sctvRefererOrigin;
  }

  return sanitized;
}

bool _isSuccessStatus(int? statusCode) =>
    statusCode != null && statusCode >= 200 && statusCode < 300;

final class _DioImageFileServiceResponse implements FileServiceResponse {
  _DioImageFileServiceResponse({
    required this.response,
    required this.body,
    required this.uri,
  }) : _receivedTime = DateTime.now();

  final Response<ResponseBody> response;
  final ResponseBody body;
  final Uri? uri;
  final DateTime _receivedTime;

  @override
  Stream<List<int>> get content => body.stream;

  @override
  int? get contentLength =>
      int.tryParse(_firstHeader(HttpHeaders.contentLengthHeader) ?? '');

  @override
  int get statusCode => response.statusCode ?? HttpStatus.internalServerError;

  @override
  String? get eTag => _firstHeader(HttpHeaders.etagHeader);

  @override
  DateTime get validTill {
    var ageDuration = _defaultCacheAge;
    final controlHeader = _firstHeader(HttpHeaders.cacheControlHeader);

    if (controlHeader != null) {
      for (final rawDirective in controlHeader.split(',')) {
        final directive = rawDirective.trim().toLowerCase();
        if (directive == 'no-cache') {
          ageDuration = Duration.zero;
        } else if (directive.startsWith('max-age=')) {
          final seconds = int.tryParse(directive.substring('max-age='.length));
          if (seconds != null && seconds > 0) {
            ageDuration = Duration(seconds: seconds);
          }
        }
      }
    }

    return _receivedTime.add(ageDuration);
  }

  @override
  String get fileExtension {
    final contentType = _firstHeader(HttpHeaders.contentTypeHeader)
        ?.split(';')
        .first
        .trim()
        .toLowerCase();

    switch (contentType) {
      case 'image/jpeg':
      case 'image/jpg':
        return '.jpg';
      case 'image/png':
        return '.png';
      case 'image/webp':
        return '.webp';
      case 'image/gif':
        return '.gif';
      case 'image/avif':
        return '.avif';
    }

    final path = uri?.path.toLowerCase() ?? '';
    const knownExtensions = <String>['.jpg', '.jpeg', '.png', '.webp', '.gif'];
    for (final ext in knownExtensions) {
      if (path.endsWith(ext)) {
        return ext == '.jpeg' ? '.jpg' : ext;
      }
    }

    return '.img';
  }

  String? _firstHeader(String name) {
    final values = response.headers.value(name);
    if (values != null && values.isNotEmpty) {
      return values;
    }

    final target = name.toLowerCase();
    for (final entry in body.headers.entries) {
      if (entry.key.toLowerCase() == target && entry.value.isNotEmpty) {
        return entry.value.first;
      }
    }
    return null;
  }
}
