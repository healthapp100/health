import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/service_providers.dart';
import 'auth_contact.dart';
import 'auth_errors.dart';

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
      setState(() => _errorText = 'Enter the code you received');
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
      setState(() => _infoText = 'A new code is on its way.');
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canResend = _secondsUntilResend <= 0 && !_isResending && !_isSubmitting;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Enter the code', style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text('Sent to ${widget.contact.value}'),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _otpController,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    maxLength: 8,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    autofillHints: const [AutofillHints.oneTimeCode],
                    decoration: InputDecoration(
                      labelText: 'OTP',
                      counterText: '',
                      errorText: _errorText,
                      helperText: _infoText,
                    ),
                    onSubmitted: (_) => _verify(),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _verify,
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Verify'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: canResend ? _resend : null,
                    child: Text(
                      _secondsUntilResend > 0
                          ? 'Resend code in ${_secondsUntilResend}s'
                          : 'Resend code',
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
}
