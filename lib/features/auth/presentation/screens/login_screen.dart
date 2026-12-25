import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:emergency108_app/core/theme/app_theme.dart';
import 'package:emergency108_app/features/auth/data/auth_repository.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static final _phoneRegex = RegExp(r'^[6-9]\d{9}$');
  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _phoneFocusNode = FocusNode();
  Timer? _cooldownTimer;
  String _role = 'PUBLIC';
  bool _isPhoneValid = false;
  bool _isLoading = false;
  bool _isPressed = false;
  int _cooldownSeconds = 0;

  @override
  void initState() {
    super.initState();
    _phoneController.addListener(_validatePhone);
  }

  void _validatePhone() {
    final valid = _phoneRegex.hasMatch(_phoneController.text);
    if (valid != _isPhoneValid) setState(() => _isPhoneValid = valid);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _phoneController
      ..removeListener(_validatePhone)
      ..dispose();
    _phoneFocusNode.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = 30);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldownSeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _sendOtp() async {
    if (!_isPhoneValid || _isLoading || _cooldownSeconds > 0) return;
    setState(() => _isLoading = true);
    try {
      await ref.read(authRepositoryProvider).sendOtp(
            _phoneController.text,
            _role,
          );
      if (!mounted) return;
      _startCooldown();
      context.push(
        '/otp',
        extra: {'phone': _phoneController.text, 'role': _role},
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppTheme.ink,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      size: 40,
                      color: AppTheme.primaryRed,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Enter your mobile number',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: AppTheme.ink,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.7,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "We'll send a verification code for instant emergency dispatch.",
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF71717A),
                          height: 1.5,
                        ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'MOBILE NUMBER',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF71717A),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        height: 58,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: AppTheme.canvas,
                          border: Border.all(color: AppTheme.line),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          children: [
                            Text('🇮🇳', style: TextStyle(fontSize: 18)),
                            SizedBox(width: 8),
                            Text(
                              '+91',
                              style: TextStyle(
                                color: AppTheme.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          focusNode: _phoneFocusNode,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.done,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onSubmitted: (_) => _sendOtp(),
                          style: const TextStyle(
                            color: AppTheme.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          decoration: InputDecoration(
                            hintText: '98765 43210',
                            counterText: '',
                            errorText: _phoneController.text.isEmpty ||
                                    _isPhoneValid
                                ? null
                                : 'Enter a valid 10-digit mobile number',
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppTheme.ink,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'CONTINUE AS',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF71717A),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _roleChoice('PUBLIC', 'Citizen'),
                      const SizedBox(width: 10),
                      _roleChoice('DRIVER', 'Ambulance driver'),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const SizedBox(height: 36),
                  GestureDetector(
                    onTapDown: (_) => setState(() => _isPressed = true),
                    onTapCancel: () => setState(() => _isPressed = false),
                    onTapUp: (_) {
                      setState(() => _isPressed = false);
                      if (_isPhoneValid && !_isLoading) {
                        HapticFeedback.mediumImpact();
                        _sendOtp();
                      }
                    },
                    child: AnimatedScale(
                      scale: _isPressed ? 0.97 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.ink,
                            disabledBackgroundColor:
                                _isPhoneValid ? AppTheme.ink : const Color(0xFFD4D4D8),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _cooldownSeconds > 0
                                      ? 'Try again in ${_cooldownSeconds}s'
                                      : 'Continue',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Your information is used only to coordinate emergency response.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF71717A),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roleChoice(String value, String label) {
    final selected = _role == value;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () => setState(() => _role = value),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppTheme.ink : AppTheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppTheme.ink : AppTheme.line,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppTheme.ink,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
