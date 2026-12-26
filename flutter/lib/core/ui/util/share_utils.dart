import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Signature wrapping `SharePlus.instance.share` for testability.
typedef SctvShareHandler = Future<ShareResult> Function(ShareParams params);

/// Single canonical share handler provider shared across Watch and Downloads.
final sctvShareHandlerProvider = Provider<SctvShareHandler>((ref) {
  return SharePlus.instance.share;
});

/// Computes a non-empty global popover anchor rectangle for iPad share sheets.
Rect? resolveShareOrigin(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject is! RenderBox || !renderObject.hasSize) {
    return null;
  }

  final size = renderObject.size;
  if (size.isEmpty) {
    return null;
  }

  return renderObject.localToGlobal(Offset.zero) & size;
}

/// Builds a concise localized share summary from episode metadata.
String buildVideoShareText({
  required String title,
  required String programmeName,
  String? broadcastDate,
}) {
  final parts = <String>[
    title.trim(),
    if (programmeName.trim().isNotEmpty) programmeName.trim(),
    if (broadcastDate != null && broadcastDate.trim().isNotEmpty)
      broadcastDate.trim(),
  ];
  return parts.join(' · ');
}
