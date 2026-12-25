import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_autofill/sms_autofill.dart';

import 'package:emergency108_app/core/services/fcm_notification_service.dart';
import 'package:emergency108_app/core/theme/app_theme.dart';
import 'package:emergency108_app/features/auth/data/auth_repository.dart';

class OtpScreen extends ConsumerStatefulWidget {
  final String phone;
  final String role;

  const OtpScreen({super.key, required this.phone, required this.role});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());
  final ValueNotifier<int> _secondsRemaining = ValueNotifier(30);
  Timer? _timer;
  bool _isVerifying = false;
  bool _isOtpComplete = false;
  bool _autoSubmitScheduled = false;

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_checkOtpComplete);
    }
    for (final node in _focusNodes) {
      node.addListener(_handleFocusChange);
    }
    _startTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes.first.requestFocus();
    });
    _listenForSmsCode();
  }

  Future<void> _listenForSmsCode() async {
    try {
      await SmsAutoFill().listenForCode();
    } catch (error) {
      debugPrint('SMS autofill unavailable: $error');
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _secondsRemaining.value = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining.value <= 1) {
        _secondsRemaining.value = 0;
        timer.cancel();
      } else {
        _secondsRemaining.value--;
      }
    });
  }

  void _checkOtpComplete() {
    final complete = _controllers.every((controller) => controller.text.isNotEmpty);
    if (!mounted) return;
    setState(() {
      _isOtpComplete = complete;
      if (!complete) _autoSubmitScheduled = false;
    });
    if (complete && !_isVerifying && !_autoSubmitScheduled) {
      _autoSubmitScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _verifyOtp();
      });
    }
  }

  void _handleFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller
        ..removeListener(_checkOtpComplete)
        ..dispose();
    }
    for (final node in _focusNodes) {
      node
        ..removeListener(_handleFocusChange)
        ..dispose();
    }
    _timer?.cancel();
    _secondsRemaining.dispose();
    SmsAutoFill().unregisterListener();
    super.dispose();
  }

  Future<void> _resendOtp() async {
    if (_isVerifying || _secondsRemaining.value > 0) return;
    for (final controller in _controllers) {
      controller.clear();
    }
    _autoSubmitScheduled = false;
    _focusNodes.first.requestFocus();
    try {
      await ref.read(authRepositoryProvider).sendOtp(widget.phone, widget.role);
      if (!mounted) return;
      _startTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A new code has been sent.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _controllers.map((controller) => controller.text).join();
    if (otp.length != 6 || _isVerifying) return;
    setState(() => _isVerifying = true);
    try {
      await ref.read(authRepositoryProvider).verifyOtp(widget.phone, otp);
      if (!mounted) return;
      unawaited(_registerNotifications());
      final prefs = await SharedPreferences.getInstance();
      final profileComplete = prefs.getBool('is_profile_complete') ?? false;
      final role = (prefs.getString('user_role') ?? widget.role).toUpperCase();
      if (!mounted) return;
      if (!profileComplete) {
        context.go('/profile');
      } else if (role == 'DRIVER') {
        context.go('/driver-home');
      } else {
        context.go('/home');
      }
    } catch (error) {
      _autoSubmitScheduled = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _registerNotifications() async {
    try {
      final service = FCMNotificationService();
      final token = await service.initialize();
      if (token != null) {
        await ref.read(authRepositoryProvider).registerFcmToken(token);
        service.setupForegroundHandler();
      }
    } catch (error) {
      debugPrint('Optional push setup failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 44),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => context.go('/home'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primaryRed,
                        shape: const StadiumBorder(),
                        side: const BorderSide(color: Color(0xFFFFD1D1)),
                      ),
                      child: const Text('SOS Without Login  →'),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Enter your verification code',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: AppTheme.ink,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.7,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'We sent a 6-digit code to +91 ${widget.phone}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF71717A),
                        ),
                  ),
                  const SizedBox(height: 32),
                  Row(
                    children: List.generate(6, (index) {
                      final isFocused = _focusNodes[index].hasFocus;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: index == 5 ? 0 : 8),
                          child: AnimatedScale(
                            key: ValueKey('${index}_${_controllers[index].text}'),
                            scale: _controllers[index].text.isEmpty ? 1 : 1.04,
                            duration: const Duration(milliseconds: 150),
                            curve: Curves.easeOutBack,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 130),
                              height: 58,
                              decoration: BoxDecoration(
                                color: AppTheme.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isFocused ? AppTheme.ink : AppTheme.line,
                                  width: isFocused ? 1.5 : 1,
                                ),
                              ),
                              child: TextField(
                                controller: _controllers[index],
                                focusNode: _focusNodes[index],
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                maxLength: 1,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.ink,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                                decoration: const InputDecoration(
                                  counterText: '',
                                  filled: false,
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.only(bottom: 2),
                                ),
                                onChanged: (value) {
                                  if (value.isNotEmpty && index < 5) {
                                    _focusNodes[index + 1].requestFocus();
                                  } else if (value.isEmpty && index > 0) {
                                    _focusNodes[index - 1].requestFocus();
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 24),
                  ValueListenableBuilder<int>(
                    valueListenable: _secondsRemaining,
                    builder: (context, seconds, _) => Text(
                      seconds > 0
                          ? 'Resend code in 00:${seconds.toString().padLeft(2, '0')}'
                          : 'You can request a new code',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF71717A),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  ValueListenableBuilder<int>(
                    valueListenable: _secondsRemaining,
                    builder: (context, seconds, _) => TextButton(
                      onPressed: seconds == 0 ? _resendOtp : null,
                      child: const Text('Resend code'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isOtpComplete && !_isVerifying
                          ? _verifyOtp
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ink,
                        disabledBackgroundColor: const Color(0xFFD4D4D8),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isVerifying
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Verify code',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextButton.icon(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Change mobile number'),
                    style: TextButton.styleFrom(foregroundColor: AppTheme.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
