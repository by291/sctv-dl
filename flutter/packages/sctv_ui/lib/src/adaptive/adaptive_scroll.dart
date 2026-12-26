import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'platform_adaptive.dart';

/// Returns platform-native scroll physics.
///
/// Uses [BouncingScrollPhysics] on iOS (layered atop
/// [AlwaysScrollableScrollPhysics] by default so pull-to-refresh remains usable
/// on short lists) and [ClampingScrollPhysics] on Android, where Material 3
/// adds stretching overscroll automatically.
ScrollPhysics adaptiveScrollPhysics(
  BuildContext context, {
  ScrollPhysics? parent,
}) {
  if (isCupertinoPlatform(context)) {
    return BouncingScrollPhysics(
      parent: parent ?? const AlwaysScrollableScrollPhysics(),
    );
  }

  return ClampingScrollPhysics(parent: parent);
}

/// Sliver scroll view using [CupertinoSliverRefreshControl] on iOS and
/// Material [RefreshIndicator] on Android.
class AdaptiveRefreshScrollView extends StatelessWidget {
  /// Creates an [AdaptiveRefreshScrollView].
  const AdaptiveRefreshScrollView({
    super.key,
    required this.onRefresh,
    required this.slivers,
    this.controller,
  });

  /// Asynchronous callback triggered by pull-to-refresh.
  final Future<void> Function() onRefresh;

  /// Body slivers displayed inside the scroll view.
  final List<Widget> slivers;

  /// Optional scroll controller for preserving or controlling scroll offset.
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    // Always layer atop AlwaysScrollableScrollPhysics so pull-to-refresh works
    // on short or empty lists on both iOS and Android.
    final physics = adaptiveScrollPhysics(
      context,
      parent: const AlwaysScrollableScrollPhysics(),
    );

    if (isCupertinoPlatform(context)) {
      return CustomScrollView(
        controller: controller,
        physics: physics,
        slivers: <Widget>[
          CupertinoSliverRefreshControl(onRefresh: onRefresh),
          ...slivers,
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: CustomScrollView(
        controller: controller,
        physics: physics,
        slivers: slivers,
      ),
    );
  }
}
