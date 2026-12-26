import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'providers.dart';
import 'routes.dart';

/// Root application widget wiring SCTV theme, optional Android dynamic color,
/// adaptive scrolling physics, and GoRouter navigation.
class SctvApp extends ConsumerWidget {
  /// Creates an [SctvApp].
  ///
  /// Supply [router] in tests to inject custom route builders or observers.
  const SctvApp({
    super.key,
    this.router,
  });

  /// Optional router override; defaults to [sctvRouterProvider].
  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Select only theme-affecting preference fields so pinning programmes or
    // toggling playback/download preferences never rebuilds MaterialApp.router.
    final themePrefs = ref.watch(
      userPreferencesProvider.select((asyncPrefs) {
        final prefs = asyncPrefs.value ?? UserPreferences.defaults;
        return (
          themeMode: prefs.themeMode,
          useDynamicColor: prefs.useDynamicColor,
        );
      }),
    );
    final activeRouter = router ?? ref.watch(sctvRouterProvider);
    final themeMode = _toThemeMode(themePrefs.themeMode);

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        // Wallpaper dynamic color is strictly an opt-in Android 12+ enhancement.
        final enableDynamic = themePrefs.useDynamicColor &&
            defaultTargetPlatform == TargetPlatform.android;

        return MaterialApp.router(
          title: '观察四川',
          debugShowCheckedModeBanner: false,
          routerConfig: activeRouter,
          themeMode: themeMode,
          theme: SctvTheme.light(
            dynamicScheme: enableDynamic ? lightDynamic : null,
          ),
          darkTheme: SctvTheme.dark(
            dynamicScheme: enableDynamic ? darkDynamic : null,
          ),
          scrollBehavior: const _AdaptiveScrollBehavior(),
          builder: (context, child) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final baseStyle = isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark;
            // Anchor root system bar icon polarity to the active app theme so
            // popping WatchScreen (which overrides to light icons over cinema
            // black) immediately restores dark status bar icons in light mode.
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: baseStyle.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
    );
  }

  ThemeMode _toThemeMode(ThemePreference preference) {
    return switch (preference) {
      ThemePreference.system => ThemeMode.system,
      ThemePreference.light => ThemeMode.light,
      ThemePreference.dark => ThemeMode.dark,
    };
  }
}

class _AdaptiveScrollBehavior extends MaterialScrollBehavior {
  const _AdaptiveScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return adaptiveScrollPhysics(context);
  }
}
