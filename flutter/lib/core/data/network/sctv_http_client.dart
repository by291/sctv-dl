import 'package:dio/dio.dart';
import 'package:sctv_mobile/core/model/model.dart';

const String _refererHeaderName = 'Referer';
const String _refererHeaderLower = 'referer';

/// Returns the SCTV `Referer` header map if and only if [url] passes
/// [isTrustedMediaUrl]; returns an empty map for all untrusted URLs.
Map<String, String> buildTrustedRefererHeaders(String url) {
  if (!isTrustedMediaUrl(url)) {
    return const <String, String>{};
  }
  return const <String, String>{_refererHeaderName: sctvRefererOrigin};
}

/// Dio interceptor enforcing trusted-host `Referer` injection.
///
/// Any existing `Referer` header (regardless of casing) is removed first so
/// duplicates never occur and the header can never leak to untrusted hosts.
final class TrustedRefererInterceptor extends Interceptor {
  /// Creates a [TrustedRefererInterceptor].
  const TrustedRefererInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final refererKeys = options.headers.keys
        .where((key) => key.toLowerCase() == _refererHeaderLower)
        .toList(growable: false);
    for (final key in refererKeys) {
      options.headers.remove(key);
    }

    final resolvedUrl = _tryResolveUriString(options);
    if (resolvedUrl != null && isTrustedMediaUrl(resolvedUrl)) {
      options.headers[_refererHeaderName] = sctvRefererOrigin;
    }

    handler.next(options);
  }

  String? _tryResolveUriString(RequestOptions options) {
    try {
      return options.uri.toString();
    } on FormatException {
      return null;
    }
  }
}

/// Creates a hardened [Dio] client shared by upstream metadata APIs and the
/// cover image cache manager.
///
/// Redirects are strictly disabled (`followRedirects: false`, `maxRedirects: 0`)
/// and only HTTP `200..299` responses pass [BaseOptions.validateStatus] so any
/// `3xx` redirect fails explicitly instead of crossing trust boundaries.
Dio createSctvDio({
  HttpClientAdapter? adapter,
  Duration connectTimeout = sctvConnectTimeout,
  Duration receiveTimeout = sctvReceiveTimeout,
}) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      followRedirects: false,
      maxRedirects: 0,
      validateStatus: _isSuccessStatus,
    ),
  );

  dio.interceptors.add(const TrustedRefererInterceptor());

  if (adapter != null) {
    dio.httpClientAdapter = adapter;
  }

  return dio;
}

/// Convenience alias retained for metadata data source wiring.
Dio createSctvMetadataDio({HttpClientAdapter? adapter}) =>
    createSctvDio(adapter: adapter);

bool _isSuccessStatus(int? statusCode) =>
    statusCode != null && statusCode >= 200 && statusCode < 300;
