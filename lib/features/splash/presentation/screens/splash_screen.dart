import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/services/auth_session_service.dart';
import '../../../../core/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _pulseScale;
  late Animation<double> _pulseFade;
  static const Duration _minimumSplashDuration = Duration(milliseconds: 2200);

  @override
  void initState() {
    super.initState();
    
    // Animation Setup
    _controller = AnimationController(
       duration: _minimumSplashDuration,
       vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutExpo),
    );
    final pulseCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutExpo,
    );
    _pulseScale = Tween<double>(begin: 0.55, end: 1.45).animate(pulseCurve);
    _pulseFade = Tween<double>(begin: 0.75, end: 0).animate(pulseCurve);

    _controller.forward();

    // Navigate after animation and check
    _checkAuthAndNavigate();
  }

  Future<void> _checkAuthAndNavigate() async {
    // Keep branding visible briefly, but avoid a fixed multi-second startup wait.
    final results = await Future.wait([
      Future.delayed(_minimumSplashDuration),
      SharedPreferences.getInstance(),
    ]);
    final prefs = results[1] as SharedPreferences;
    
    if (!mounted) return;

    if (!AppConfig.hasBackend) {
      if (prefs.getString('user_role') == null) {
        await prefs.setString('user_role', 'PUBLIC');
      }
      if (mounted) context.go('/home');
      return;
    }

    final token = await AuthSessionService().readAuthToken();
    // Normalize role string to handle casing or whitespace issues
    final roleString = (prefs.getString('user_role') ?? 'PUBLIC').toUpperCase().trim();
    final isProfileComplete = prefs.getBool('is_profile_complete') ?? false;
    
    // FIX: debug prints only appear in debug builds
    if (kDebugMode) {
      debugPrint('==========================================');
      debugPrint('SPLASH DEBUG:');
      debugPrint('Raw Role: ${prefs.getString("user_role")}');
      debugPrint('Normalized Role: $roleString');
      debugPrint('Profile Complete: $isProfileComplete');
      debugPrint('==========================================');
    }

    if (token != null) {
      if (roleString == 'DRIVER') {
        // Driver -> check location, then Driver Dashboard
        final locationGranted = await _isLocationGranted();
        if (!mounted) return;
        context.go(locationGranted ? '/driver-home' : '/location-permission');
      } else {
        // User -> Check Profile
        if (!isProfileComplete) {
          // Force Profile Setup first — location check happens after profile
          context.go('/profile');
        } else {
          // Normal Home — gate on location permission
          final locationGranted = await _isLocationGranted();
          if (!mounted) return;
          context.go(locationGranted ? '/home' : '/location-permission');
        }
      }
    } else {
      // Not Logged In -> Show Intro (Get Started)
      context.go('/intro');
    }
  }

  /// Returns true only when location service is ON and permission is granted.
  /// Does NOT request permission — that's handled by LocationPermissionScreen.
  Future<bool> _isLocationGranted() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final perm = await Geolocator.checkPermission();
    return perm == LocationPermission.whileInUse || perm == LocationPermission.always;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF09090B),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = _controller.value;
          final textOpacity = Curves.easeOut.transform(
            ((progress - 0.2) / 0.45).clamp(0.0, 1.0).toDouble(),
          );
          final subtitleOpacity = Curves.easeOut.transform(
            ((progress - 0.42) / 0.35).clamp(0.0, 1.0).toDouble(),
          );
          final slide = (1 - textOpacity) * 18;
          return Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: ScaleTransition(
                    scale: _pulseScale,
                    child: FadeTransition(
                      opacity: _pulseFade,
                      child: CustomPaint(
                        painter: _PulsePainter(progress),
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: _scaleAnimation,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.add_rounded,
                            color: AppTheme.primaryRed,
                            size: 56,
                            weight: 900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Opacity(
                      opacity: textOpacity,
                      child: Transform.translate(
                        offset: Offset(0, slide),
                        child: Text(
                          'EMERGENCY 108',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Opacity(
                      opacity: subtitleOpacity,
                      child: Text(
                        'RAPID MEDICAL DISPATCH  •  INDIA',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFA1A1AA),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 32,
                right: 32,
                bottom: 56,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: const Color(0xFF27272A),
                    valueColor:
                        const AlwaysStoppedAnimation(AppTheme.primaryRed),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  final double progress;

  const _PulsePainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (var index = 0; index < 2; index++) {
      final phase = (progress + index * 0.38) % 1;
      final radius = 30 + phase * 70;
      final paint = Paint()
        ..color = AppTheme.primaryRed.withOpacity((1 - phase) * 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PulsePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
