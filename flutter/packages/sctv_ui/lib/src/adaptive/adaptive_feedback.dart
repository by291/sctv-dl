import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/sctv_theme.dart';
import 'platform_adaptive.dart';

OverlayEntry? _activeFeedbackEntry;

/// Displays lightweight transient feedback with an optional action (such as Undo).
///
/// Uses a Material 3 floating [SnackBar] on Android and a rounded pill overlay
/// banner positioned above the bottom safe area on iOS.
void showAdaptiveFeedback(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  if (!isCupertinoPlatform(context)) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        action: actionLabel != null && onAction != null
            ? SnackBarAction(
                label: actionLabel,
                onPressed: onAction,
              )
            : null,
      ),
    );
    return;
  }

  _dismissActiveBanner();

  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _CupertinoFeedbackBanner(
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      onDismiss: () {
        if (_activeFeedbackEntry == entry) {
          _activeFeedbackEntry = null;
        }
        if (entry.mounted) {
          entry.remove();
        }
      },
    ),
  );

  _activeFeedbackEntry = entry;
  overlay.insert(entry);
}

void _dismissActiveBanner() {
  final existing = _activeFeedbackEntry;
  _activeFeedbackEntry = null;
  if (existing != null && existing.mounted) {
    existing.remove();
  }
}

class _CupertinoFeedbackBanner extends StatefulWidget {
  const _CupertinoFeedbackBanner({
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.duration,
    required this.onDismiss,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_CupertinoFeedbackBanner> createState() =>
      _CupertinoFeedbackBannerState();
}

class _CupertinoFeedbackBannerState extends State<_CupertinoFeedbackBanner> {
  Timer? _timer;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, _dismissOnce);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _dismissOnce() {
    if (_dismissed) {
      return;
    }
    _dismissed = true;
    _timer?.cancel();
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomOffset = media.padding.bottom + media.viewInsets.bottom + 16;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xE8242938)
        : const Color(0xE81C202C);

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomOffset,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    widget.message,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (widget.actionLabel != null &&
                    widget.onAction != null) ...<Widget>[
                  const SizedBox(width: 12),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    onPressed: () {
                      final action = widget.onAction;
                      _dismissOnce();
                      action?.call();
                    },
                    child: Text(
                      widget.actionLabel!,
                      style: const TextStyle(
                        color: SctvColors.darkPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
