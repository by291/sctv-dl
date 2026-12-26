/// Exhaustive domain failure hierarchy shared across SCTV layers, matching the
/// web and Android failure taxonomy with localized Chinese user-facing messages.
sealed class ProgrammeFailure implements Exception {
  /// Localized Chinese message suitable for display or diagnostics.
  final String message;

  /// Optional underlying exception or error that triggered this failure.
  final Object? cause;

  /// Creates a [ProgrammeFailure] carrying a localized [message] and optional [cause].
  const ProgrammeFailure(this.message, {this.cause});

  @override
  String toString() => '$runtimeType: $message';
}

/// Upstream request exceeded its configured deadline or timed out.
final class TimeoutFailure extends ProgrammeFailure {
  /// Creates a [TimeoutFailure].
  const TimeoutFailure({
    String message = '请求超时，请稍后重试',
    super.cause,
  }) : super(message);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimeoutFailure &&
          other.message == message &&
          other.cause == cause;

  @override
  int get hashCode => Object.hash(TimeoutFailure, message, cause);
}

/// Upstream returned a non-2xx HTTP status or a disallowed 3xx redirect.
final class HttpFailure extends ProgrammeFailure {
  /// HTTP status code received from upstream, when available.
  final int? statusCode;

  /// Creates an [HttpFailure].
  const HttpFailure({
    this.statusCode,
    String message = '服务响应异常，请稍后重试',
    super.cause,
  }) : super(message);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HttpFailure &&
          other.statusCode == statusCode &&
          other.message == message &&
          other.cause == cause;

  @override
  int get hashCode => Object.hash(HttpFailure, statusCode, message, cause);
}

/// Upstream HTTP succeeded, but its JSON envelope reported a business error (`rs != 200`).
final class BusinessFailure extends ProgrammeFailure {
  /// Upstream envelope status code (`rs`), when provided.
  final int? code;

  /// Creates a [BusinessFailure].
  const BusinessFailure({
    this.code,
    String message = '接口返回业务异常',
    super.cause,
  }) : super(message);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BusinessFailure &&
          other.code == code &&
          other.message == message &&
          other.cause == cause;

  @override
  int get hashCode => Object.hash(BusinessFailure, code, message, cause);
}

/// Payload failed schema validation, exceeded the 2 MiB cap, or violated ID constraints.
final class MalformedFailure extends ProgrammeFailure {
  /// Creates a [MalformedFailure].
  const MalformedFailure({
    String message = '数据格式异常，无法解析',
    super.cause,
  }) : super(message);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MalformedFailure &&
          other.message == message &&
          other.cause == cause;

  @override
  int get hashCode => Object.hash(MalformedFailure, message, cause);
}

/// Transport-level error prevented receiving a valid HTTP response.
final class NetworkFailure extends ProgrammeFailure {
  /// Creates a [NetworkFailure].
  const NetworkFailure({
    String message = '网络连接失败，请检查网络后重试',
    super.cause,
  }) : super(message);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NetworkFailure &&
          other.message == message &&
          other.cause == cause;

  @override
  int get hashCode => Object.hash(NetworkFailure, message, cause);
}

/// Local SQLite, preferences, or media export storage error.
final class StorageFailure extends ProgrammeFailure {
  /// Creates a [StorageFailure].
  const StorageFailure({
    String message = '本地存储读写失败',
    super.cause,
  }) : super(message);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StorageFailure &&
          other.message == message &&
          other.cause == cause;

  @override
  int get hashCode => Object.hash(StorageFailure, message, cause);
}
