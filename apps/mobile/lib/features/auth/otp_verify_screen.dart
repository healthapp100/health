import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/service_providers.dart';
import 'auth_contact.dart';
import 'auth_errors.dart';
import 'auth_shell.dart';

class OtpVerifyScreen extends ConsumerStatefulWidget {
  final AuthContact contact;
  const OtpVerifyScreen({super.key, required this.contact});

  @override
  ConsumerState<OtpVerifyScreen> createState() => _OtpVerifyScreenState();
}

class _OtpVerifyScreenState extends ConsumerState<OtpVerifyScreen> {
  static const _resendCooldownSeconds = 30;

  final _otpController = TextEditingController();
  Timer? _cooldownTimer;
  int _secondsUntilResend = _resendCooldownSeconds;
  bool _isSubmitting = false;
  bool _isResending = false;
  String? _errorText;
  String? _infoText;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _secondsUntilResend = _resendCooldownSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _secondsUntilResend--);
      if (_secondsUntilResend <= 0) timer.cancel();
    });
  }

  Future<void> _verify() async {
    final code = _otpController.text.trim();
    if (code.length < 4) {
      setState(() => _errorText = 'Enter the code we sent you.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      if (widget.contact.isEmail) {
        await authService.verifyEmailOtp(email: widget.contact.value, otp: code);
      } else {
        await authService.verifyPhoneOtp(phoneE164: widget.contact.value, otp: code);
      }
      if (!mounted) return;
      // Signed in. The router sends a user who hasn't given the essential DPDP consents to the
      // consent screen (and staff to their console) — see app_router.dart's redirect.
      context.go('/home');
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _isResending = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      if (widget.contact.isEmail) {
        await authService.sendEmailOtp(widget.contact.value);
      } else {
        await authService.sendPhoneOtp(widget.contact.value);
      }
      if (!mounted) return;
      _startCooldown();
      setState(() => _infoText = 'We sent a new code.');
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canResend = _secondsUntilResend <= 0 && !_isResending && !_isSubmitting;
    return AuthShell(
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthHeading(
            title: 'Enter the code',
            subtitle: 'We sent it to ${widget.contact.value}.',
          ),
          const SizedBox(height: 28),
          OtpField(
            controller: _otpController,
            hasError: _errorText != null,
            onSubmitted: _verify,
          ),
          AuthMessage(error: _errorText, info: _infoText),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSubmitting ? null : _verify,
              child: _isSubmitting ? const ButtonSpinner() : const Text('Verify'),
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: canResend ? _resend : null,
            child: Text(
              _secondsUntilResend > 0 ? 'Resend code in ${_secondsUntilResend}s' : 'Resend code',
            ),
          ),
        ],
      ),
    );
  }
}
