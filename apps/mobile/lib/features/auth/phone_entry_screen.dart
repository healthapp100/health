import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import 'auth_contact.dart';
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

enum _Channel { phone, email, password }

class _PhoneEntryScreenState extends ConsumerState<PhoneEntryScreen> {
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordEmailController = TextEditingController();
  final _passwordController = TextEditingController();
  _Channel _channel = _Channel.phone;
  bool _isSignUp = false;
  bool _isSubmitting = false;
  bool _obscure = true;
  String? _errorText;
  String? _infoText;

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    _passwordEmailController.dispose();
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
    if (phoneE164 == null) {
      setState(() => _errorText = 'Enter a 10-digit mobile number.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });
    try {
      await ref.read(authServiceProvider).sendPhoneOtp(phoneE164);
      if (!mounted) return;
      context.push('/auth/verify', extra: AuthContact.phone(phoneE164));
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitEmail() async {
    final email = _emailController.text.trim();
    if (!_isValidEmail(email)) {
      setState(() => _errorText = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });
    try {
      await ref.read(authServiceProvider).sendEmailOtp(email);
      if (!mounted) return;
      context.push('/auth/verify', extra: AuthContact.email(email));
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitPassword() async {
    final email = _passwordEmailController.text.trim();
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
          // Supabase's "Confirm email" setting is on — no session yet until the user clicks the
          // link mailed to them, so there's nothing to redirect into.
          setState(() {
            _infoText = 'We sent a confirmation link to $email. Open it, then sign in.';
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
    final email = _passwordEmailController.text.trim();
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

  Future<void> _continueWithGoogle() async {
    try {
      await ref.read(authServiceProvider).signInWithGoogleOAuth();
    } catch (e) {
      if (mounted) setState(() => _errorText = friendlyAuthError(e));
    }
  }

  void _selectChannel(int i) => setState(() {
        _channel = _Channel.values[i];
        _errorText = null;
        _infoText = null;
      });

  String get _heading => switch (_channel) {
        _Channel.phone || _Channel.email => 'Sign in',
        _Channel.password => _isSignUp ? 'Create your account' : 'Sign in',
      };

  String get _subheading => switch (_channel) {
        _Channel.phone => 'We will text a one-time code to your mobile number.',
        _Channel.email => 'We will email a one-time code to you.',
        _Channel.password => _isSignUp
            ? 'Use your email and a password of at least 8 characters.'
            : 'Use the email and password you signed up with.',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return AuthShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthHeading(title: _heading, subtitle: _subheading),
          const SizedBox(height: 24),
          AuthTabs(
            labels: const ['Phone', 'Email', 'Password'],
            selected: _channel.index,
            onChanged: _isSubmitting ? null : _selectChannel,
          ),
          const SizedBox(height: 24),
          if (_channel == _Channel.phone)
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              autofocus: true,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              decoration: const InputDecoration(prefixText: '+91  ', labelText: 'Mobile number'),
              onSubmitted: (_) => _submitPhone(),
            )
          else if (_channel == _Channel.email)
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email address'),
              onSubmitted: (_) => _submitEmail(),
            )
          else ...[
            TextField(
              controller: _passwordEmailController,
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
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onSubmitted: (_) => _submitPassword(),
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
                      _Channel.password => _submitPassword,
                    },
              child: _isSubmitting
                  ? const ButtonSpinner()
                  : Text(
                      switch (_channel) {
                        _Channel.phone || _Channel.email => 'Send code',
                        _Channel.password => _isSignUp ? 'Create account' : 'Sign in',
                      },
                    ),
            ),
          ),
          if (_channel == _Channel.password) ...[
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
                  child: Text(_isSignUp ? 'I already have an account' : 'Create an account'),
                ),
                if (!_isSignUp)
                  TextButton(
                    onPressed: _isSubmitting ? null : _forgotPassword,
                    child: const Text('Forgot password'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Divider(color: p.hairline)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('or', style: theme.textTheme.bodySmall),
              ),
              Expanded(child: Divider(color: p.hairline)),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _isSubmitting ? null : _continueWithGoogle,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('G', style: theme.textTheme.titleLarge),
                  const SizedBox(width: 10),
                  const Text('Continue with Google'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
