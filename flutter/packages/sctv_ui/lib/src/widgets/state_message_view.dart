import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../adaptive/platform_adaptive.dart';

/// Calm centered placeholder view for empty, error, or offline states.
class StateMessageView extends StatelessWidget {
  /// Creates a [StateMessageView].
  const StateMessageView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  /// Leading status icon rendered inside a soft circular halo.
  final IconData icon;

  /// Primary concise status heading.
  final String title;

  /// Optional supporting explanation.
  final String? message;

  /// Optional action button label.
  final String? actionLabel;

  /// Callback invoked when the action button is tapped.
  final VoidCallback? onAction;

  /// Whether to use compact spacing and a smaller icon halo.
  final bool compact;

  /// Reference content height (64 halo + 16 gap + 22 title + 6 gap + 40 two-line
  /// message) used to anchor the top of the icon halo consistently across tabs
  /// whose description text wraps to different line counts.
  static const double _referenceBlockHeight = 148.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAction = actionLabel != null && onAction != null;
    final haloSize = compact ? 48.0 : 64.0;
    final iconSize = compact ? 24.0 : 30.0;

    final body = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 24,
        vertical: compact ? 20 : 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: haloSize,
              height: haloSize,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: iconSize,
                color: colorScheme.primary,
              ),
            ),
            SizedBox(height: compact ? 12 : 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: (compact
                      ? theme.textTheme.titleSmall
                      : theme.textTheme.titleMedium)
                  ?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            if (message != null && message!.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
            if (hasAction) ...<Widget>[
              SizedBox(height: compact ? 14 : 20),
              if (isCupertinoPlatform(context))
                CupertinoButton.filled(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                  onPressed: onAction,
                  child: Text(actionLabel!),
                )
              else
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 10,
                    ),
                  ),
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
            ],
          ],
        ),
      ),
    );

    if (compact) {
      return Center(child: body);
    }

    return _StableAnchorBox(
      referenceBlockHeight: _referenceBlockHeight + 48.0,
      child: body,
    );
  }
}

/// Positions [child] horizontally centered and vertically anchored using a
/// fixed [referenceBlockHeight] when height is bounded, while supporting
/// intrinsic dimension queries (e.g. inside `SliverFillRemaining`).
class _StableAnchorBox extends SingleChildRenderObjectWidget {
  const _StableAnchorBox({
    required this.referenceBlockHeight,
    super.child,
  });

  final double referenceBlockHeight;

  @override
  _RenderStableAnchorBox createRenderObject(BuildContext context) {
    return _RenderStableAnchorBox(referenceBlockHeight: referenceBlockHeight);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderStableAnchorBox renderObject,
  ) {
    renderObject.referenceBlockHeight = referenceBlockHeight;
  }
}

class _RenderStableAnchorBox extends RenderShiftedBox {
  _RenderStableAnchorBox({required double referenceBlockHeight})
      : _referenceBlockHeight = referenceBlockHeight,
        super(null);

  double _referenceBlockHeight;

  set referenceBlockHeight(double value) {
    if (_referenceBlockHeight == value) {
      return;
    }
    _referenceBlockHeight = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childSize =
        child?.getDryLayout(constraints.loosen()) ?? Size.zero;
    return _resolveSize(constraints, childSize);
  }

  @override
  void performLayout() {
    final currentChild = child;
    if (currentChild == null) {
      size = constraints.smallest;
      return;
    }

    currentChild.layout(constraints.loosen(), parentUsesSize: true);
    final childSize = currentChild.size;
    size = _resolveSize(constraints, childSize);

    final dx = math.max(0.0, (size.width - childSize.width) / 2);
    final double dy = constraints.hasBoundedHeight
        ? ((size.height - _referenceBlockHeight) / 2)
            .clamp(0.0, math.max(0.0, size.height - childSize.height))
            .toDouble()
        : 0.0;
    (currentChild.parentData! as BoxParentData).offset = Offset(dx, dy);
  }

  Size _resolveSize(BoxConstraints constraints, Size childSize) {
    final width =
        constraints.hasBoundedWidth ? constraints.maxWidth : childSize.width;
    final height =
        constraints.hasBoundedHeight ? constraints.maxHeight : childSize.height;
    return constraints.constrain(Size(width, height));
  }
}
