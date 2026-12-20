import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/service_providers.dart';
import 'auth_errors.dart';
import 'auth_shell.dart';

/// Phone+OTP is the intended primary login (BLUEPRINT.md §2.3), but sending real SMS requires a
/// DLT-registered Indian SMS aggregator, which needs its own business/compliance setup — see
/// AuthService.sendEmailOtp's doc comment. Email OTP and Email+Password are offered as equally
/// real (not mocked) ways to sign in and exercise the rest of the auth/RLS flow via a toggle,
/// rather than removing the phone option entirely — it's still the target default.
class PhoneEntryScreen extends ConsumerStatefulWidget {
  const PhoneEntryScreen({super.key});

  @override
  ConsumerState<PhoneEntryScreen> createState() => _PhoneEntryScreenState();
}

enum _Channel { phone, email }

class _PhoneEntryScreenState extends ConsumerState<PhoneEntryScreen> {
  final _phoneController = TextEditingController();
  final _passcodeController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  _Channel _channel = _Channel.phone;
  bool _isSignUp = true;
  bool _isSubmitting = false;
  bool _obscure = true;
  String? _errorText;
  String? _infoText;

  @override
  void dispose() {
    _phoneController.dispose();
    _passcodeController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _toE164(String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length == 10) return '+91$digitsOnly';
    if (digitsOnly.length == 12 && digitsOnly.startsWith('91')) {
      return '+$digitsOnly';
    }
    return null;
  }

  bool _isValidEmail(String raw) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(raw.trim());
  }

  Future<void> _submitPhone() async {
    final phoneE164 = _toE164(_phoneController.text);
    final passcode = _passcodeController.text;
    if (phoneE164 == null) {
      setState(() {
        _errorText = 'Enter a 10-digit mobile number.';
        _infoText = null;
      });
      return;
    }
    if (_isSignUp && passcode.length < 8) {
      setState(() {
        _errorText = 'Use a passcode of at least 8 characters.';
        _infoText = null;
      });
      return;
    }
    if (passcode.isEmpty) {
      setState(() {
        _errorText = 'Enter your passcode.';
        _infoText = null;
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      if (_isSignUp) {
        final response = await authService.signUpWithPhone(
          phoneE164: phoneE164,
          passcode: passcode,
        );
        if (!mounted) return;
        if (response.session == null) {
          setState(() {
            _infoText = 'Account created. Please log in with your mobile number and passcode.';
            _isSignUp = false;
          });
          return;
        }
        await _goPastAuth();
      } else {
        await authService.signInWithPhone(
          phoneE164: phoneE164,
          passcode: passcode,
        );
        if (!mounted) return;
        await _goPastAuth();
      }
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (!_isValidEmail(email)) {
      setState(() {
        _errorText = 'Enter a valid email address.';
        _infoText = null;
      });
      return;
    }
    if (_isSignUp && password.length < 8) {
      setState(() {
        _errorText = 'Use a password of at least 8 characters.';
        _infoText = null;
      });
      return;
    }
    if (password.isEmpty) {
      setState(() {
        _errorText = 'Enter your password.';
        _infoText = null;
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      if (_isSignUp) {
        final response = await authService.signUpWithPassword(
          email: email,
          password: password,
        );
        if (!mounted) return;
        if (response.session == null) {
          setState(() {
            _infoText = 'Account created. Please log in with your email and password.';
            _isSignUp = false;
          });
          return;
        }
        await _goPastAuth();
      } else {
        await authService.signInWithPassword(email: email, password: password);
        if (!mounted) return;
        await _goPastAuth();
      }
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // Signed in. The router sends a user without the essential DPDP consents to the consent
  // screen, and staff to their console (app_router.dart's redirect) — nothing to decide here.
  Future<void> _goPastAuth() async {
    if (!mounted) return;
    context.go('/home');
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (!_isValidEmail(email)) {
      setState(() {
        _errorText = 'Enter your email address first.';
        _infoText = null;
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      await ref.read(authServiceProvider).resetPasswordForEmail(email);
      if (mounted) {
        setState(() => _infoText = 'If $email has an account, we have sent a reset link.');
      }
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _selectChannel(int i) => setState(() {
        _channel = _Channel.values[i];
        _errorText = null;
        _infoText = null;
      });

  String get _heading => _isSignUp ? 'Create your account' : 'Log in';

  String get _subheading => switch (_channel) {
        _Channel.phone => _isSignUp
            ? 'Enter your mobile number and set a passcode (at least 8 characters).'
            : 'Log in with your mobile number and passcode.',
        _Channel.email => _isSignUp
            ? 'Enter your email and set a password (at least 8 characters).'
            : 'Log in with your email and password.',
      };

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthHeading(title: _heading, subtitle: _subheading),
          const SizedBox(height: 24),
          AuthTabs(
            labels: const ['Phone', 'Email'],
            selected: _channel.index,
            onChanged: _isSubmitting ? null : _selectChannel,
          ),
          const SizedBox(height: 24),
          if (_channel == _Channel.phone) ...[
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              autofocus: true,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              decoration: const InputDecoration(prefixText: '+91  ', labelText: 'Mobile number'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passcodeController,
              obscureText: _obscure,
              autofillHints: [_isSignUp ? AutofillHints.newPassword : AutofillHints.password],
              decoration: InputDecoration(
                labelText: _isSignUp ? 'Set passcode' : 'Passcode',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show passcode' : 'Hide passcode',
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onSubmitted: (_) => _submitPhone(),
            ),
          ] else ...[
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email address'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: _obscure,
              autofillHints: [_isSignUp ? AutofillHints.newPassword : AutofillHints.password],
              decoration: InputDecoration(
                labelText: _isSignUp ? 'Set password' : 'Password',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onSubmitted: (_) => _submitEmail(),
            ),
          ],
          AuthMessage(error: _errorText, info: _infoText),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSubmitting
                  ? null
                  : switch (_channel) {
                      _Channel.phone => _submitPhone,
                      _Channel.email => _submitEmail,
                    },
              child: _isSubmitting
                  ? const ButtonSpinner()
                  : Text(_isSignUp ? 'Create account' : 'Log in'),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: _isSubmitting
                    ? null
                    : () => setState(() {
                          _isSignUp = !_isSignUp;
                          _errorText = null;
                          _infoText = null;
                        }),
                child: Text(_isSignUp ? 'Already have an account? Log in' : 'New here? Create an account'),
              ),
              if (!_isSignUp && _channel == _Channel.email)
                TextButton(
                  onPressed: _isSubmitting ? null : _forgotPassword,
                  child: const Text('Forgot password'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
