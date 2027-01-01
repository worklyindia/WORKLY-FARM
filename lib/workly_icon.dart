import 'package:flutter/material.dart';

/// Consistent Material icon treatment for Workly Mart.
/// Keeps the existing platform-native icon family and avoids extra packages.
class WorklyIcon extends StatelessWidget {
  const WorklyIcon(
    this.data, {
    super.key,
    this.selected = false,
    this.size = 22,
    this.color,
  });

  final IconData data;
  final bool selected;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Icon(
        data,
        size: selected ? size + 1 : size,
        color: color,
        semanticLabel: null,
      );
}
