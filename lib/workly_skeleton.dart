import 'dart:async';

import 'package:flutter/material.dart';

/// Stable product-card placeholder shown only after the initial 200 ms grace period.
class WorklyProductSkeleton extends StatelessWidget {
  const WorklyProductSkeleton({super.key, required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = colors.surfaceContainerHighest;
    return Container(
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
    );
  }
}

/// Fades real cards in after a skeleton handoff, staggered by 50 ms per card.
/// When no skeleton was shown, it returns the child immediately.
class WorklyHandoff extends StatefulWidget {
  const WorklyHandoff({
    super.key,
    required this.index,
    required this.enabled,
    required this.child,
  });

  final int index;
  final bool enabled;
  final Widget child;

  @override
  State<WorklyHandoff> createState() => _WorklyHandoffState();
}

class _WorklyHandoffState extends State<WorklyHandoff> {
  Timer? _staggerTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled || widget.index == 0) {
      _visible = true;
    } else {
      _staggerTimer = Timer(Duration(milliseconds: widget.index * 50), () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  void didUpdateWidget(covariant WorklyHandoff oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) {
      _staggerTimer?.cancel();
      if (widget.index == 0) {
        _visible = true;
      } else {
        _visible = false;
        _staggerTimer = Timer(Duration(milliseconds: widget.index * 50), () {
          if (mounted) setState(() => _visible = true);
        });
      }
    }
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: Duration(milliseconds: reduceMotion ? 90 : 200),
      curve: Curves.easeOut,
      child: widget.child,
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
