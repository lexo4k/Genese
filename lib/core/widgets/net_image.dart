import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';

/// Every remote image in TelaViva goes through here so loading and missing
/// artwork look the same everywhere.
class NetImage extends StatelessWidget {
  const NetImage({
    required this.url,
    this.fit = BoxFit.cover,
    this.fallbackIcon = Icons.movie_outlined,
    super.key,
  });

  final String? url;
  final BoxFit fit;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final source = url;
    if (source == null) return _Placeholder(icon: fallbackIcon);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Decode close to the rendered size instead of keeping a full
        // 4K backdrop in memory for a small poster/card. This reduces
        // memory pressure while scrolling, especially on phones and TVs.
        final pixelRatio = MediaQuery.devicePixelRatioOf(context)
            .clamp(1.0, 2.0);
        int? decodeSize(double value) {
          if (!value.isFinite || value <= 0) return null;
          return (value * pixelRatio).round().clamp(1, 3072);
        }

        return CachedNetworkImage(
          imageUrl: source,
          fit: fit,
          memCacheWidth: decodeSize(constraints.maxWidth),
          memCacheHeight: decodeSize(constraints.maxHeight),
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, _) => const _Placeholder(),
          errorWidget: (_, _, _) => _Placeholder(icon: fallbackIcon),
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.icon});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.posterPlaceholder,
      child: icon == null
          ? const SizedBox.expand()
          : Center(
              child: Icon(icon, color: AppColors.screenDim, size: 22),
            ),
    );
  }
}
