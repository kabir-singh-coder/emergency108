import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';

class SosActivationButton extends StatefulWidget {
  final VoidCallback onEmergencyTriggered;

  const SosActivationButton({
    super.key,
    required this.onEmergencyTriggered,
  });

  @override
  State<SosActivationButton> createState() => _SosActivationButtonState();
}

class _SosActivationButtonState extends State<SosActivationButton>
    with TickerProviderStateMixin {
  late final AnimationController _holdController;
  late final AnimationController _radarController;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_triggered) {
          _triggered = true;
          HapticFeedback.heavyImpact();
          widget.onEmergencyTriggered();
        }
      });
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
  }

  @override
  void dispose() {
    _holdController.dispose();
    _radarController.dispose();
    super.dispose();
  }

  void _startHold(TapDownDetails _) {
    _triggered = false;
    HapticFeedback.selectionClick();
    _holdController.forward(from: 0);
  }

  void _stopHold() {
    if (!_triggered) _holdController.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 224,
          height: 224,
          child: AnimatedBuilder(
            animation: Listenable.merge([_radarController, _holdController]),
            builder: (context, _) => CustomPaint(
              painter: _RadarPainter(
                pulse: _radarController.value,
                hold: _holdController.value,
              ),
              child: Center(
                child: GestureDetector(
                  onTapDown: _startHold,
                  onTapUp: (_) => _stopHold(),
                  onTapCancel: _stopHold,
                  child: AnimatedScale(
                    scale: _holdController.isAnimating ? 0.94 : 1,
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOutCubic,
                    child: Container(
                      width: 188,
                      height: 188,
                      decoration: const BoxDecoration(
                        color: AppTheme.primaryRed,
                        shape: BoxShape.circle,
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_rounded, color: Colors.white, size: 36),
                          SizedBox(height: 2),
                          Text(
                            'SOS',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'HOLD TO ALERT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Hold for 3 seconds to alert 112 and share your GPS by SMS',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF71717A), fontSize: 13),
        ),
      ],
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double pulse;
  final double hold;

  const _RadarPainter({required this.pulse, required this.hold});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = AppTheme.primaryRed.withOpacity(0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var index = 0; index < 2; index++) {
      final phase = (pulse + index * 0.5) % 1;
      canvas.drawCircle(center, 95 + phase * 14, ringPaint);
    }
    if (hold > 0) {
      final progressPaint = Paint()
        ..color = AppTheme.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 109),
        -1.5708,
        6.2832 * hold,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) =>
      pulse != oldDelegate.pulse || hold != oldDelegate.hold;
}
