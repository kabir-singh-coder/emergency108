import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum LiveMapPinType { user, ambulance, hospital, emergency }

class LiveMapPin extends StatefulWidget {
  final LiveMapPinType type;
  final String? label;

  const LiveMapPin({super.key, required this.type, this.label});

  @override
  State<LiveMapPin> createState() => _LiveMapPinState();
}

class _LiveMapPinState extends State<LiveMapPin>
    with SingleTickerProviderStateMixin {
  AnimationController? _pulse;

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant LiveMapPin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.type != widget.type) _syncPulse();
  }

  void _syncPulse() {
    _pulse?.dispose();
    _pulse = null;
    if (widget.type == LiveMapPinType.user ||
        widget.type == LiveMapPinType.ambulance) {
      _pulse = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.type) {
      case LiveMapPinType.user:
        return AnimatedBuilder(
          animation: _pulse!,
          builder: (context, _) {
            final progress = _pulse!.value;
            return Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 16 + progress * 24,
                  height: 16 + progress * 24,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withOpacity(
                      0.18 * (1 - progress),
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF2563EB).withOpacity(
                        0.7 * (1 - progress),
                      ),
                      width: 1,
                    ),
                  ),
                ),
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ],
            );
          },
        );
      case LiveMapPinType.ambulance:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.ink,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                  color: AppTheme.primaryRed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 12,
                ),
              ),
              const SizedBox(width: 5),
              AnimatedBuilder(
                animation: _pulse!,
                builder: (context, child) => Transform.scale(
                  scale: 0.8 + _pulse!.value * 0.4,
                  child: child,
                ),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppTheme.green,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                widget.label == null ? 'AMB • LIVE' : 'AMB • ${widget.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.25,
                ),
              ),
            ],
          ),
        );
      case LiveMapPinType.hospital:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.primaryRed),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: AppTheme.primaryRed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 15),
              ),
              if (widget.label != null) ...[
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    widget.label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      case LiveMapPinType.emergency:
        return Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppTheme.primaryRed,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(
            Icons.emergency_rounded,
            color: Colors.white,
            size: 19,
          ),
        );
    }
  }
}
