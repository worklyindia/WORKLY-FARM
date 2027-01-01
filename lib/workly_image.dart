import 'package:flutter/material.dart';

import 'workly_theme.dart';

/// Responsive network media with a stable aspect ratio, bounded decoded size,
/// in-memory ImageCache support, intentional fit/focal alignment and real
/// loading/error placeholders. No image is stretched to fill a different ratio.
class WorklyNetworkImage extends StatelessWidget {
  const WorklyNetworkImage({
    super.key,
    required this.url,
    this.aspectRatio = WorklyImageRatio.thumbnail,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.decorative = false,
    this.radius = WorklyRadius.image,
    this.maxCacheDimension = 1600,
    this.placeholderIcon = Icons.image_outlined,
  });

  final String url;
  final double aspectRatio;
  final BoxFit fit;
  final Alignment alignment;
  final String? semanticLabel;
  final bool decorative;
  final double radius;
  final int maxCacheDimension;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final safeRatio = aspectRatio.isFinite && aspectRatio > 0
        ? aspectRatio
        : WorklyImageRatio.thumbnail;
    return LayoutBuilder(builder: (context, constraints) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final logicalWidth = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : 480.0;
      final cacheWidth = (logicalWidth * dpr)
          .round()
          .clamp(1, maxCacheDimension)
          .toInt();
      return AspectRatio(
        aspectRatio: safeRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Image.network(
              url,
              width: double.infinity,
              height: double.infinity,
              fit: fit,
              alignment: alignment,
              cacheWidth: cacheWidth,
              semanticLabel: decorative ? null : semanticLabel,
              excludeFromSemantics: decorative,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const _WorklyImageState(icon: Icons.downloading_outlined),
              errorBuilder: (context, error, stackTrace) =>
                  _WorklyImageState(icon: placeholderIcon),
            ),
          ),
        ),
      );
    });
  }
}

class _WorklyImageState extends StatelessWidget {
  const _WorklyImageState({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Icon(
          icon,
          size: 30,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
}

/// Circular profile/store mark with a safe fallback and decoded-size hint.
class WorklyNetworkAvatar extends StatelessWidget {
  const WorklyNetworkAvatar({
    super.key,
    required this.url,
    this.radius = 18,
    this.semanticLabel,
    this.fallbackIcon = Icons.person_outline,
  });

  final String url;
  final double radius;
  final String? semanticLabel;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final diameter = radius * 2;
    final pixels = (diameter * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(1, 512)
        .toInt();
    return SizedBox(
      key: const ValueKey('workly-network-avatar'),
      width: diameter,
      height: diameter,
      child: ClipOval(
        child: Image.network(
          url,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
          cacheWidth: pixels,
          semanticLabel: semanticLabel,
          errorBuilder: (context, error, stackTrace) => ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Icon(
              fallbackIcon,
              size: radius,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Icon(
                    fallbackIcon,
                    size: radius,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
        ),
      ),
    );
  }
}
