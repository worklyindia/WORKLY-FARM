import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Shared motion tokens for Workly Mart's touch interactions.
class WorklyMotion {
  WorklyMotion._();

  static const SpringDescription fingerSpring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 38,
  );
  static const SpringDescription sheetSpring = SpringDescription(
    mass: 1,
    stiffness: 280,
    damping: 34,
  );
  static const Duration handoffFade = Duration(milliseconds: 200);
  static const Duration reducedMotionFade = Duration(milliseconds: 90);
}

/// Adds an interruptible, spring-settled 0.97 press response without
/// participating in the gesture arena, so scrolling and child taps still work.
class WorklyPressable extends StatefulWidget {
  const WorklyPressable({super.key, required this.child});
  final Widget child;

  @override
  State<WorklyPressable> createState() => _WorklyPressableState();
}

class _WorklyPressableState extends State<WorklyPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scale =
      AnimationController.unbounded(vsync: this)..value = 1;
  final Set<int> _activePointers = <int>{};
  bool _reducedPressed=false;
  bool _pressed=false;

  void _setScale(double target) {
    if (!mounted) return;
    _scale.stop();
    if (MediaQuery.of(context).disableAnimations) {
      _scale.value=1;
      final pressed=target<1;
      if(_reducedPressed!=pressed)setState(()=>_reducedPressed=pressed);
    } else {
      if(_reducedPressed || _pressed != (target < 1)) {
        setState(() { _reducedPressed=false; _pressed=target < 1; });
      }
      if (target < 1) {
        // Rebuild the transform synchronously on pointer-down; release is spring-settled.
        _scale.value = target;
      } else {
        _scale.animateWith(
          SpringSimulation(WorklyMotion.fingerSpring, _scale.value, target, 0),
        );
      }
    }
  }

  void _down(PointerDownEvent event) {
    _activePointers.add(event.pointer);
    if (_activePointers.length == 1) _setScale(.97);
  }

  void _up(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isEmpty) _setScale(1);
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: AnimatedBuilder(
          animation: _scale,
          child: widget.child,
          builder: (context, child) {
            if (MediaQuery.of(context).disableAnimations) {
              return AnimatedOpacity(
                opacity: _reducedPressed ? 0.88 : 1.0,
                duration: WorklyMotion.reducedMotionFade,
                curve: Curves.easeOut,
                child: child,
              );
            }
            return Transform.scale(scale: _pressed ? .97 : _scale.value, child: child);
          },
        ),
      );
}
