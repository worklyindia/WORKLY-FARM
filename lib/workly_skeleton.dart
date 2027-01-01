import 'package:flutter/material.dart';

/// Stable product-card placeholder used while the first catalogue snapshot loads.
class WorklyProductSkeleton extends StatelessWidget {
  const WorklyProductSkeleton({super.key, required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = colors.surfaceContainerHighest;
    return TweenAnimationBuilder<double>(
      key: ValueKey('home-skeleton-$index'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 200 + (index * 50)),
      curve: Curves.easeOut,
      builder: (context, opacity, child) => Opacity(opacity: opacity, child: child),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.outlineVariant.withOpacity(.65)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Container(width: double.infinity, color: base)),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SkeletonLine(width: double.infinity, height: 11, color: base),
                  const SizedBox(height: 8),
                  _SkeletonLine(width: 74, height: 8, color: base),
                  const SizedBox(height: 9),
                  _SkeletonLine(width: 88, height: 13, color: base),
                  const SizedBox(height: 9),
                  _SkeletonLine(width: double.infinity, height: 30, color: base),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({required this.width, required this.height, required this.color});
  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
  );
}
