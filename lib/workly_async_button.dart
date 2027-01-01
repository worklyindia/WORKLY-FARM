import 'package:flutter/material.dart';

/// A button for real asynchronous work. It locks immediately on activation,
/// announces pending state, and only reports success after the callback returns.
class WorklyAsyncButton extends StatefulWidget {
  const WorklyAsyncButton({
    super.key,
    required this.label,
    required this.pendingLabel,
    required this.onPressed,
    this.successMessage,
    this.failurePrefix = 'Action failed',
    this.icon,
    this.variant = WorklyAsyncButtonVariant.filled,
  });

  final String label;
  final String pendingLabel;
  final Future<void> Function() onPressed;
  final String? successMessage;
  final String failurePrefix;
  final IconData? icon;
  final WorklyAsyncButtonVariant variant;

  @override
  State<WorklyAsyncButton> createState() => _WorklyAsyncButtonState();
}

enum WorklyAsyncButtonVariant { filled, tonal, outlined }

class _WorklyAsyncButtonState extends State<WorklyAsyncButton> {
  bool _pending = false;

  Future<void> _run() async {
    if (_pending) return;
    setState(() => _pending = true);
    try {
      await widget.onPressed();
      if (!mounted) return;
      final message = widget.successMessage;
      if (message != null && message.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${widget.failurePrefix}: $error')),
      );
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final child = AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
      child: _pending
          ? Row(
              key: const ValueKey('pending'),
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(widget.pendingLabel, overflow: TextOverflow.ellipsis)),
              ],
            )
          : Row(
              key: const ValueKey('idle'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 18),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );

    return Semantics(
      liveRegion: true,
      button: true,
      enabled: !_pending,
      label: _pending ? widget.pendingLabel : widget.label,
      child: switch (widget.variant) {
        WorklyAsyncButtonVariant.tonal => FilledButton.tonal(
            onPressed: _pending ? null : _run,
            child: child,
          ),
        WorklyAsyncButtonVariant.outlined => OutlinedButton(
            onPressed: _pending ? null : _run,
            child: child,
          ),
        WorklyAsyncButtonVariant.filled => FilledButton(
            onPressed: _pending ? null : _run,
            child: child,
          ),
      },
    );
  }
}
