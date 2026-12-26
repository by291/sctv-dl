import 'package:flutter/animation.dart';

/// Shared motion durations, curves, and corner radii tokens across `core/ui`,
/// `core/media`, and `features/`.
abstract final class SctvMotion {
  /// Quick micro-interaction duration (press feedback, chip selection).
  static const Duration fast = Duration(milliseconds: 120);

  /// Standard UI transition duration (controls fade, banner show/hide).
  static const Duration normal = Duration(milliseconds: 180);

  /// Medium surface transition duration (calendar month page swipe, side drawer).
  static const Duration medium = Duration(milliseconds: 220);

  /// Emphasized layout transition duration (batch bar reveal).
  static const Duration slow = Duration(milliseconds: 280);

  /// Default deceleration curve for entering and settling motion.
  static const Curve standardCurve = Curves.easeOutCubic;

  /// Compact corner radius for thumbnails, chips, and badges.
  static const double radiusSm = 10;

  /// Standard card and input corner radius.
  static const double radiusMd = 12;

  /// Large card and container corner radius.
  static const double radiusLg = 16;

  /// Modal dialog and bottom sheet corner radius.
  static const double radiusSheet = 20;
}
