import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns whatever a sign-in call threw into one sentence a patient can act on. Raw exception
/// text ("AuthException(message: ..., statusCode: 400)") is never shown to a user.
String friendlyAuthError(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  final text = error.toString();
  if (error is TimeoutException || text.contains('SocketException') || text.contains('ClientException')) {
    return 'No internet connection. Check your network and try again.';
  }
  if (error is AuthException) {
    final message = error.message.toLowerCase();
    final code = (error.code ?? '').toLowerCase();
    if (error.statusCode == '429' || code.contains('rate_limit') || message.contains('rate limit')) {
      return 'Too many attempts. Please wait a minute before trying again.';
    }
    if (message.contains('invalid login credentials')) {
      return 'That email and password don’t match. Check them or use “Forgot password”.';
    }
    if (message.contains('email not confirmed')) {
      return 'Please confirm your email first — check your inbox for the link.';
    }
    if (message.contains('token has expired') ||
        message.contains('invalid') && message.contains('token') ||
        code == 'otp_expired') {
      return 'That code is incorrect or has expired. Request a new one.';
    }
    if (message.contains('already registered') || code == 'user_already_exists') {
      return 'An account with this email already exists. Try signing in instead.';
    }
    if (message.contains('password') && message.contains('characters')) {
      return 'Choose a longer password (at least 8 characters).';
    }
    if (message.contains('signups not allowed') || code == 'signup_disabled') {
      return 'New sign-ups are currently turned off.';
    }
    if (message.contains('unsupported phone provider') || message.contains('sms')) {
      return 'We couldn’t send the SMS code right now. Try signing in with email instead.';
    }
    return error.message.isNotEmpty ? error.message : fallback;
  }
  return fallback;
}
