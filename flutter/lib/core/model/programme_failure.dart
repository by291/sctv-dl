import 'package:freezed_annotation/freezed_annotation.dart';

part 'programme_failure.freezed.dart';

/// Exhaustive domain failure hierarchy shared across SCTV layers, matching the
/// web and Android failure taxonomy with localized Chinese user-facing messages.
@freezed
sealed class ProgrammeFailure with _$ProgrammeFailure implements Exception {
  const ProgrammeFailure._();

  /// Upstream request exceeded its configured deadline or timed out.
  const factory ProgrammeFailure.timeout({
    @Default('请求超时，请稍后重试') String message,
    Object? cause,
  }) = TimeoutFailure;

  /// Upstream returned a non-2xx HTTP status or a disallowed 3xx redirect.
  const factory ProgrammeFailure.http({
    int? statusCode,
    @Default('服务响应异常，请稍后重试') String message,
    Object? cause,
  }) = HttpFailure;

  /// Upstream HTTP succeeded, but its JSON envelope reported a business error (`rs != 200`).
  const factory ProgrammeFailure.business({
    int? code,
    @Default('接口返回业务异常') String message,
    Object? cause,
  }) = BusinessFailure;

  /// Payload failed schema validation, exceeded the 2 MiB cap, or violated ID constraints.
  const factory ProgrammeFailure.malformed({
    @Default('数据格式异常，无法解析') String message,
    Object? cause,
  }) = MalformedFailure;

  /// Transport-level error prevented receiving a valid HTTP response.
  const factory ProgrammeFailure.network({
    @Default('网络连接失败，请检查网络后重试') String message,
    Object? cause,
  }) = NetworkFailure;

  /// Local SQLite, preferences, or media export storage error.
  const factory ProgrammeFailure.storage({
    @Default('本地存储读写失败') String message,
    Object? cause,
  }) = StorageFailure;
}
