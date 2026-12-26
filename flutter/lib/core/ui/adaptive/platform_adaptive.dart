import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Returns `true` when the active theme targets Apple iOS conventions.
///
/// Reading [ThemeData.platform] keeps runtime adaptation and widget tests
/// overriding `platform` completely consistent.
bool isCupertinoPlatform(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.iOS;

/// Builds a platform-native route page for GoRouter and Navigator 2.0 stacks.
///
/// Uses [CupertinoPage] on iOS to preserve interactive left-edge swipe back,
/// and [MaterialPage] on Android for standard Material 3 transitions.
Page<T> buildAdaptivePage<T>({
  required BuildContext context,
  required LocalKey key,
  required Widget child,
  String? name,
  Object? arguments,
  String? restorationId,
  bool fullscreenDialog = false,
}) {
  if (isCupertinoPlatform(context)) {
    return CupertinoPage<T>(
      key: key,
      name: name,
      arguments: arguments,
      restorationId: restorationId,
      fullscreenDialog: fullscreenDialog,
      child: child,
    );
  }

  return MaterialPage<T>(
    key: key,
    name: name,
    arguments: arguments,
    restorationId: restorationId,
    fullscreenDialog: fullscreenDialog,
    child: child,
  );
}

/// Platform-adaptive toggle switch backed by [Switch.adaptive].
class AdaptiveSwitch extends StatelessWidget {
  /// Creates an [AdaptiveSwitch].
  const AdaptiveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeTrackColor,
  });

  /// Current on/off state.
  final bool value;

  /// Called when the user toggles the switch, or `null` to disable interaction.
  final ValueChanged<bool>? onChanged;

  /// Optional track fill color when enabled; defaults to the primary brand accent.
  final Color? activeTrackColor;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Switch.adaptive(
      value: value,
      onChanged: onChanged,
      activeTrackColor: activeTrackColor ?? primary,
    );
  }
}

/// Interactive card surface with platform-native press feedback.
///
/// On iOS, renders subtle opacity/scale feedback with zero Material ink splash.
/// On Android, renders a clean Material ink ripple clipped to [borderRadius].
class AdaptivePressCard extends StatefulWidget {
  /// Creates an [AdaptivePressCard].
  const AdaptivePressCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.color,
    this.border,
    this.margin = EdgeInsets.zero,
    this.padding = EdgeInsets.zero,
    this.clipBehavior = Clip.antiAlias,
    this.semanticLabel,
  });

  /// Content displayed inside the card.
  final Widget child;

  /// Callback invoked on tap.
  final VoidCallback? onTap;

  /// Callback invoked on long press.
  final VoidCallback? onLongPress;

  /// Corner radius for both clipping and Android ink ripple bounds.
  final BorderRadius borderRadius;

  /// Optional background fill color.
  final Color? color;

  /// Optional subtle outline drawn around the card surface.
  final BorderSide? border;

  /// Outer spacing around the interactive card.
  final EdgeInsetsGeometry margin;

  /// Inner padding surrounding [child].
  final EdgeInsetsGeometry padding;

  /// Clip mode applied to [child].
  final Clip clipBehavior;

  /// Optional accessibility label for screen readers.
  final String? semanticLabel;

  @override
  State<AdaptivePressCard> createState() => _AdaptivePressCardState();
}

class _AdaptivePressCardState extends State<AdaptivePressCard> {
  static const Duration _pressDuration = Duration(milliseconds: 100);
  bool _pressed = false;

  bool get _isInteractive => widget.onTap != null || widget.onLongPress != null;

  void _setPressed(bool next) {
    if (_pressed == next || !mounted) {
      return;
    }
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final paddedChild = Padding(
      padding: widget.padding,
      child: widget.child,
    );

    if (isCupertinoPlatform(context)) {
      return Padding(
        padding: widget.margin,
        child: Semantics(
          button: widget.onTap != null,
          label: widget.semanticLabel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            onTapDown: _isInteractive ? (_) => _setPressed(true) : null,
            onTapUp: _isInteractive ? (_) => _setPressed(false) : null,
            onTapCancel: _isInteractive ? () => _setPressed(false) : null,
            child: AnimatedScale(
              scale: _pressed ? 0.985 : 1.0,
              duration: _pressDuration,
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: _pressed ? 0.78 : 1.0,
                duration: _pressDuration,
                curve: Curves.easeOutCubic,
                child: ClipRRect(
                  borderRadius: widget.borderRadius,
                  clipBehavior: widget.clipBehavior,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: widget.borderRadius,
                      border: widget.border != null
                          ? Border.fromBorderSide(widget.border!)
                          : null,
                    ),
                    child: paddedChild,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final cardShape = RoundedRectangleBorder(
      borderRadius: widget.borderRadius,
      side: widget.border ?? BorderSide.none,
    );

    return Padding(
      padding: widget.margin,
      child: Semantics(
        button: widget.onTap != null,
        label: widget.semanticLabel,
        child: Material(
          color: widget.color ?? Colors.transparent,
          shape: cardShape,
          clipBehavior: widget.clipBehavior,
          child: InkWell(
            customBorder: RoundedRectangleBorder(
              borderRadius: widget.borderRadius,
            ),
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            child: paddedChild,
          ),
        ),
      ),
    );
  }
}
