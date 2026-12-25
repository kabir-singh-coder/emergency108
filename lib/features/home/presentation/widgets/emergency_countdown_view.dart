import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';

class EmergencyCountdownView extends StatelessWidget {
  // FIX: accept a ValueNotifier instead of a plain int so only the Text widget
  // rebuilds every second — not the entire HomeScreen tree.
  final ValueNotifier<int> countdownNotifier;
  final VoidCallback onManualDispatch;

  const EmergencyCountdownView({
    super.key,
    required this.countdownNotifier,
    required this.onManualDispatch,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
          decoration: BoxDecoration(
            color: AppTheme.ink,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.line),
          ),
          // Only this Text rebuilds every second — not the whole screen.
          child: ValueListenableBuilder<int>(
            valueListenable: countdownNotifier,
            builder: (_, value, __) => Text(
              '$value',
              style: GoogleFonts.inter(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                height: 1.0,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'seconds until auto-dispatch',
          style: GoogleFonts.inter(
            color: const Color(0xFF71717A),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 40),
        GestureDetector(
          onTap: onManualDispatch,
          child: Text(
            'Skip Wait: Dispatch Now',
            style: GoogleFonts.inter(
              color: AppTheme.primaryRed,
              fontWeight: FontWeight.w700,
              fontSize: 16,
              decoration: TextDecoration.underline,
              decorationColor: AppTheme.primaryRed,
            ),
          ),
        ),
      ],
    );
  }
}
