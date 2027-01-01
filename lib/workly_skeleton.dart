import 'dart:async';

import 'package:flutter/material.dart';

/// Stable product-card placeholder used while the first catalogue snapshot loads.
class WorklyProductSkeleton extends StatefulWidget {
  const WorklyProductSkeleton({super.key, required this.index});
  final int index;

  @override
  State<WorklyProductSkeleton> createState() => _WorklyProductSkeletonState();
}

class _WorklyProductSkeletonState extends State<WorklyProductSkeleton> {
  Timer? _staggerTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _staggerTimer = Timer(Duration(milliseconds: widget.index * 50), () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = colors.surfaceContainerHighest;
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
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
