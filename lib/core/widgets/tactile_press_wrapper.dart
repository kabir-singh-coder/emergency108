import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class TactilePressWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onPressed;

  const TactilePressWrapper({
    super.key,
    required this.child,
    required this.onPressed,
  });

  @override
  State<TactilePressWrapper> createState() => _TactilePressWrapperState();
}

class _TactilePressWrapperState extends State<TactilePressWrapper> {
  bool _pressed = false;

  void _release({required bool activate}) {
    if (!_pressed) return;
    setState(() => _pressed = false);
    if (activate) {
      HapticFeedback.selectionClick();
      widget.onPressed();
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => _release(activate: true),
          onTapCancel: () => _release(activate: false),
          child: AnimatedScale(
            scale: _pressed ? 0.97 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: widget.child,
          ),
        ),
      );
}
