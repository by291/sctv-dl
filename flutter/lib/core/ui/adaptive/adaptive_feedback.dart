import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/sctv_motion.dart';
import '../theme/sctv_theme.dart';
import 'platform_adaptive.dart';

/// Tracks the active iOS feedback banner per [OverlayState] rather than using
/// a single process-wide global so multiple navigators and tests never collide.
final Expando<OverlayEntry> _activeBannerByOverlay = Expando<OverlayEntry>(
  'sctvActiveFeedbackBanner',
);

/// Displays lightweight transient feedback with an optional action (such as Undo).
///
/// Uses a Material 3 floating [SnackBar] on Android and an animated rounded pill
/// overlay banner positioned above the caller's bottom safe area on iOS. An
/// optional [bottomOffset] adds extra vertical clearance above floating chrome.
void showAdaptiveFeedback(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
  double bottomOffset = 0,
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
        margin: bottomOffset > 0
            ? EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomOffset)
            : null,
        action: actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
    return;
  }

  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }

  final existing = _activeBannerByOverlay[overlay];
  if (existing != null) {
    _activeBannerByOverlay[overlay] = null;
    if (existing.mounted) {
      existing.remove();
    }
  }

  // Capture padding from the caller's subtree rather than the root overlay so
  // scaffold bottom chrome exposed via extendBody (e.g. frosted CupertinoTabBar)
  // is cleared automatically.
  final callerBottomPadding = MediaQuery.paddingOf(context).bottom;
  final callerBottomInset = MediaQuery.viewInsetsOf(context).bottom;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _CupertinoFeedbackBanner(
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      callerBottomPadding: callerBottomPadding,
      callerBottomInset: callerBottomInset,
      extraBottomOffset: bottomOffset,
      onDismiss: () {
        if (identical(_activeBannerByOverlay[overlay], entry)) {
          _activeBannerByOverlay[overlay] = null;
        }
        if (entry.mounted) {
          entry.remove();
        }
      },
    ),
  );

  _activeBannerByOverlay[overlay] = entry;
  overlay.insert(entry);
}

class _CupertinoFeedbackBanner extends StatefulWidget {
  const _CupertinoFeedbackBanner({
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.duration,
    required this.callerBottomPadding,
    required this.callerBottomInset,
    required this.extraBottomOffset,
    required this.onDismiss,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final double callerBottomPadding;
  final double callerBottomInset;
  final double extraBottomOffset;
  final VoidCallback onDismiss;

  @override
  State<_CupertinoFeedbackBanner> createState() =>
      _CupertinoFeedbackBannerState();
}

class _CupertinoFeedbackBannerState extends State<_CupertinoFeedbackBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController = AnimationController(
    vsync: this,
    duration: SctvMotion.normal,
    reverseDuration: SctvMotion.fast,
  );
  Timer? _timer;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_animationController.forward());
    _timer = Timer(widget.duration, _dismissOnce);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animationController.dispose();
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
    final overlayMedia = MediaQuery.of(context);
    final bottomPadding = math.max(
      widget.callerBottomPadding,
      overlayMedia.padding.bottom,
    );
    final bottomInset = math.max(
      widget.callerBottomInset,
      overlayMedia.viewInsets.bottom,
    );
    final bottomOffset =
        bottomPadding + bottomInset + widget.extraBottomOffset + 16;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xE8242938)
        : const Color(0xE81C202C);

    final hasAction = widget.actionLabel != null && widget.onAction != null;
    final curved = CurvedAnimation(
      parent: _animationController,
      curve: SctvMotion.standardCurve,
    );

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomOffset,
      // Read-only toast banners must not swallow taps meant for underlying
      // controls or modal sheets (e.g. CupertinoActionSheet on iOS).
      child: IgnorePointer(
        ignoring: !hasAction,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.25),
                end: Offset.zero,
              ).animate(curved),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 460),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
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
                      if (hasAction) ...<Widget>[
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
          ),
        ),
      ),
    );
  }
}
