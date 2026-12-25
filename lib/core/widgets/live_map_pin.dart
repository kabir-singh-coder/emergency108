import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum LiveMapPinType { user, ambulance, hospital, emergency }

class LiveMapPin extends StatelessWidget {
  final LiveMapPinType type;
  final String? label;

  const LiveMapPin({super.key, required this.type, this.label});

  @override
  Widget build(BuildContext context) {
    switch (type) {
      case LiveMapPinType.user:
        return Container(
          decoration: BoxDecoration(
            color: const Color(0x332563EB),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF2563EB), width: 2),
          ),
          child: const Center(
            child: CircleAvatar(
              radius: 6,
              backgroundColor: Color(0xFF2563EB),
            ),
          ),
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
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppTheme.green,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                label == null ? 'AMB • LIVE' : 'AMB • $label',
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
            border: Border.all(color: AppTheme.line),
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
              if (label != null) ...[
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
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
