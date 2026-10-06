import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/service_providers.dart';
import '../../models/profile.dart';

final ownProfileProvider = FutureProvider.autoDispose<Profile>((ref) {
  return ref.watch(profileServiceProvider).getOwnProfile();
});

final dependentsProvider = FutureProvider.autoDispose<List<CareRelationship>>((ref) {
  return ref.watch(profileServiceProvider).getDependents();
});

final consentStateProvider = FutureProvider.autoDispose<Map<String, bool>>((ref) {
  return ref.watch(consentServiceProvider).getCurrentConsentState();
});

/// Drives the router's consent gate: a signed-in patient without both essential DPDP consents
/// is held on /onboarding/consent. Invalidate after granting so the router re-evaluates.
final essentialConsentProvider = FutureProvider.autoDispose<bool>((ref) {
  return ref.watch(consentServiceProvider).hasEssentialConsent();
});
