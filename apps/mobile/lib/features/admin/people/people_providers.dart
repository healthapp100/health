import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_client.dart';
import 'people_models.dart';
import 'people_service.dart';

final adminPeopleServiceProvider = Provider<AdminPeopleService>((ref) {
  return AdminPeopleService(ref.watch(supabaseClientProvider));
});

final providerCredentialsProvider = FutureProvider.autoDispose
    .family<List<ProviderCredential>, VerificationFilter>((ref, filter) {
  return ref.watch(adminPeopleServiceProvider).listCredentials(filter);
});
