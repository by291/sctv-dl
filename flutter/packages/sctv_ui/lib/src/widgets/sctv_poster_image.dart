import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:sctv_domain/sctv_domain.dart';

import 'sctv_image_cache_manager.dart';
import 'shimmer_skeleton.dart';

/// Hardened 16:9-friendly poster widget backed by [SctvImageCacheManager].
///
/// Normalizes [imageUrl] via [normalizeCoverUrl] before issuing any network
/// request and renders a deterministic studio-gradient fallback whenever the
/// URL is absent, untrusted, or fails to load.
class SctvPosterImage extends StatelessWidget {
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
      content = CachedNetworkImage(
        imageUrl: normalizedUrl,
        cacheManager: cacheManager ?? SctvImageCacheManager.instance,
        width: width,
        height: height,
        fit: fit,
        fadeInDuration: const Duration(milliseconds: 180),
        fadeOutDuration: const Duration(milliseconds: 120),
        placeholder: (_, _) => ShimmerSkeleton(width: width, height: height),
        errorWidget: (_, _, _) => fallback,
      );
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
            final showLabel = constraints.maxHeight >= 64 &&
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
