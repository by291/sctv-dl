import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:sctv_mobile/core/model/model.dart';

import 'sctv_image_cache_manager.dart';
import 'shimmer_skeleton.dart';

/// Hardened 16:9-friendly poster widget backed by [SctvImageCacheManager].
///
/// Normalizes [imageUrl] via [normalizeCoverUrl] before issuing any network
/// request, sizes the in-memory decoded bitmap via `memCacheWidth` to avoid
/// decoding full 1080p bitmaps into tiny cards/thumbnails, and renders a
/// deterministic studio-gradient fallback whenever the URL is absent,
/// untrusted, or fails to load.
class SctvPosterImage extends StatelessWidget {
  /// Default upper bound for automatically derived `memCacheWidth` pixels.
  static const int defaultMaxMemCacheWidth = 960;

  /// Logical width threshold below which list thumbnails use a lightweight
  /// static surface placeholder rather than an animated shimmer gradient.
  static const double _compactPlaceholderThresholdDp = 128.0;

  /// Creates an [SctvPosterImage].
  const SctvPosterImage({
    super.key,
    required this.imageUrl,
    this.fallbackSeed,
    this.fallbackLabel,
    this.width,
    this.height,
    this.aspectRatio,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.cacheManager,
    this.memCacheWidth,
    this.memCacheHeight,
    this.maxMemCacheWidth = defaultMaxMemCacheWidth,
  });

  /// Raw upstream cover URL or root-relative `/sctv/...` path.
  final String? imageUrl;

  /// Stable seed used to select the fallback gradient palette deterministically.
  final String? fallbackSeed;

  /// Optional short label rendered on the studio-gradient fallback.
  final String? fallbackLabel;

  /// Optional fixed width.
  final double? width;

  /// Optional fixed height.
  final double? height;

  /// Optional aspect ratio wrapper (for example, `16 / 9`).
  final double? aspectRatio;

  /// Image scaling mode.
  final BoxFit fit;

  /// Optional corner radius clipping applied to both image and fallback.
  final BorderRadius borderRadius;

  /// Optional cache manager override (primarily for tests).
  final BaseCacheManager? cacheManager;

  /// Optional explicit decode width in physical pixels for `ResizeImage`.
  ///
  /// When omitted, derived automatically from [width] (or layout constraints
  /// via [LayoutBuilder]) multiplied by `MediaQuery.devicePixelRatioOf`,
  /// clamped to `[64, maxMemCacheWidth]`.
  final int? memCacheWidth;

  /// Optional explicit decode height in physical pixels for `ResizeImage`.
  final int? memCacheHeight;

  /// Maximum automatically computed `memCacheWidth` in physical pixels.
  final int maxMemCacheWidth;

  /// Computes a bounded physical-pixel decode width for [logicalWidth].
  static int resolveMemCacheWidth({
    required double logicalWidth,
    required double devicePixelRatio,
    int maxWidth = defaultMaxMemCacheWidth,
  }) {
    final safeMax = maxWidth < 64 ? 64 : maxWidth;
    final scaled = (logicalWidth * devicePixelRatio).round();
    return scaled.clamp(64, safeMax);
  }

  @override
  Widget build(BuildContext context) {
    final normalizedUrl = normalizeCoverUrl(imageUrl);
    final seed = fallbackSeed ?? fallbackLabel ?? imageUrl ?? 'SCTV';

    final fallback = _PosterFallback(
      seed: seed,
      label: fallbackLabel,
      width: width,
      height: height,
    );

    Widget content;
    if (normalizedUrl == null) {
      content = fallback;
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final fixedCacheWidth =
          memCacheWidth ??
          ((width != null && width!.isFinite && width! > 0)
              ? resolveMemCacheWidth(
                  logicalWidth: width!,
                  devicePixelRatio: dpr,
                  maxWidth: maxMemCacheWidth,
                )
              : null);

      Widget buildCachedImage(int? targetCacheWidth) {
        // Use a static surface box for tiny list thumbnails (<= 128dp) so
        // scrolling long lists never animates dozens of tiny shimmer blocks;
        // larger cards share the single global ShimmerSkeleton ticker.
        final isCompactThumbnail =
            width != null && width! <= _compactPlaceholderThresholdDp;

        return CachedNetworkImage(
          imageUrl: normalizedUrl,
          cacheManager: cacheManager ?? SctvImageCacheManager.instance,
          width: width,
          height: height,
          memCacheWidth: targetCacheWidth,
          memCacheHeight: memCacheHeight,
          fit: fit,
          fadeInDuration: const Duration(milliseconds: 180),
          fadeOutDuration: const Duration(milliseconds: 120),
          placeholder: (placeholderContext, _) => isCompactThumbnail
              ? SizedBox(
                  width: width,
                  height: height,
                  child: ColoredBox(
                    color: ShimmerSkeleton.baseColorFor(
                      Theme.of(placeholderContext).brightness,
                    ),
                  ),
                )
              : ShimmerSkeleton(width: width, height: height),
          errorWidget: (_, _, _) => fallback,
        );
      }

      if (fixedCacheWidth != null) {
        content = buildCachedImage(fixedCacheWidth);
      } else {
        // Unbounded poster cards (e.g. ProgrammeGrid, ContinueWatchingShelf,
        // SpotlightCarousel) measure their laid-out width so bitmaps are
        // decoded to display size rather than full upstream resolution.
        content = LayoutBuilder(
          builder: (layoutContext, constraints) {
            final logicalWidth =
                constraints.maxWidth.isFinite && constraints.maxWidth > 0
                ? constraints.maxWidth
                : MediaQuery.sizeOf(layoutContext).width;
            final dynamicCacheWidth = resolveMemCacheWidth(
              logicalWidth: logicalWidth,
              devicePixelRatio: dpr,
              maxWidth: maxMemCacheWidth,
            );
            return buildCachedImage(dynamicCacheWidth);
          },
        );
      }
    }

    if (borderRadius != BorderRadius.zero) {
      content = ClipRRect(borderRadius: borderRadius, child: content);
    }

    if (aspectRatio != null) {
      content = AspectRatio(aspectRatio: aspectRatio!, child: content);
    }

    return content;
  }
}

const List<List<Color>> _studioGradients = <List<Color>>[
  <Color>[Color(0xFF2B131B), Color(0xFF6B1E2A)],
  <Color>[Color(0xFF151E30), Color(0xFF243B5E)],
  <Color>[Color(0xFF1B192C), Color(0xFF3E2F5B)],
  <Color>[Color(0xFF122326), Color(0xFF1F4B52)],
  <Color>[Color(0xFF2A1D16), Color(0xFF5A3724)],
  <Color>[Color(0xFF1D202A), Color(0xFF353D52)],
];

/// Deterministic FNV-1a hash so fallback gradients stay identical across runs.
int _deterministicPaletteIndex(String seed) {
  var hash = 0x811C9DC5;
  for (final codeUnit in seed.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash % _studioGradients.length;
}

class _PosterFallback extends StatelessWidget {
  const _PosterFallback({
    required this.seed,
    required this.label,
    required this.width,
    required this.height,
  });

  final String seed;
  final String? label;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final colors = _studioGradients[_deterministicPaletteIndex(seed)];

    return SizedBox(
      key: const ValueKey<String>('sctv-poster-fallback'),
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showLabel =
                constraints.maxHeight >= 64 &&
                label != null &&
                label!.trim().isNotEmpty;
            final iconSize = constraints.maxHeight < 36
                ? 14.0
                : constraints.maxHeight < 64
                ? 18.0
                : 22.0;
            final verticalPadding = constraints.maxHeight < 64 ? 4.0 : 8.0;
            final horizontalPadding = constraints.maxWidth < 80 ? 6.0 : 10.0;

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: Center(
                child: showLabel
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.live_tv_rounded,
                            size: iconSize,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                          const SizedBox(height: 6),
                          Flexible(
                            child: Text(
                              label!.trim(),
                              maxLines: constraints.maxHeight < 88 ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Icon(
                          Icons.live_tv_rounded,
                          size: iconSize,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}
