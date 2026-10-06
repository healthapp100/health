import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/enums.dart';
import 'people_models.dart';

const _profileColumns = 'id, role, full_name, phone, email, created_at';

/// Turns any thrown object into text an admin can act on (server guard-trigger messages are
/// surfaced as-is, never a raw exception dump).
String friendlyError(Object e) {
  if (e is PostgrestException) {
    if (e.code == '23505') return 'A credential record already exists for this provider.';
    return e.message.isNotEmpty ? e.message : 'The server rejected the request.';
  }
  return 'Something went wrong. Please try again.';
}

class AdminPeopleService {
  final SupabaseClient _client;
  AdminPeopleService(this._client);

  Future<List<PersonSummary>> listUsers({
    required String query,
    AppRole? role,
    required int offset,
    int limit = 25,
  }) async {
    final safe = sanitizeSearch(query);
    var request = _client.from('profiles').select(_profileColumns);
    if (role != null) request = request.eq('role', role.wireValue);
    if (safe.isNotEmpty) {
      request = request.or('full_name.ilike.%$safe%,phone.ilike.%$safe%,email.ilike.%$safe%');
    }
    final rows = await request
        .order('created_at', ascending: false)
        .order('id')
        .range(offset, offset + limit - 1);
    return (rows as List<dynamic>)
        .map((r) => PersonSummary.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> updateRole(String profileId, AppRole role) async {
    final rows = await _client
        .from('profiles')
        .update({'role': role.wireValue})
        .eq('id', profileId)
        .select('id');
    if ((rows as List<dynamic>).isEmpty) {
      throw const PostgrestException(
        message: 'Role was not changed (no permission or user not found).',
      );
    }
  }

  Future<List<ProviderCredential>> listCredentials(VerificationFilter filter) async {
    var request = _client.from('provider_credentials').select(
          '*, profiles!profile_id($_profileColumns)',
        );
    if (filter == VerificationFilter.pending) request = request.eq('verified', false);
    if (filter == VerificationFilter.verified) request = request.eq('verified', true);
    final rows = await request.order('created_at', ascending: false).limit(200);
    return (rows as List<dynamic>)
        .map((r) => ProviderCredential.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> _requireRow(Future<dynamic> pending) async {
    final rows = await pending;
    if ((rows as List<dynamic>).isEmpty) {
      throw const PostgrestException(
        message: 'Nothing was changed (record missing or not permitted).',
      );
    }
  }

  Future<void> approve(String profileId, String adminId) => _requireRow(
        _client
            .from('provider_credentials')
            .update({
              'verified': true,
              'verified_by': adminId,
              'verified_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('profile_id', profileId)
            .select('profile_id'),
      );

  Future<void> revoke(String profileId) => _requireRow(
        _client
            .from('provider_credentials')
            .update({'verified': false, 'verified_by': null, 'verified_at': null})
            .eq('profile_id', profileId)
            .select('profile_id'),
      );

  Future<void> remove(String profileId) => _requireRow(
        _client
            .from('provider_credentials')
            .delete()
            .eq('profile_id', profileId)
            .select('profile_id'),
      );

  /// Staff-role profiles an admin may onboard as providers.
  Future<List<PersonSummary>> searchProviderProfiles(String query) async {
    final safe = sanitizeSearch(query);
    var request = _client
        .from('profiles')
        .select(_profileColumns)
        .inFilter('role', ['doctor', 'nutritionist', 'lab_staff']);
    if (safe.isNotEmpty) {
      request = request.or('full_name.ilike.%$safe%,phone.ilike.%$safe%,email.ilike.%$safe%');
    }
    final rows = await request.order('full_name', ascending: true).limit(25);
    return (rows as List<dynamic>)
        .map((r) => PersonSummary.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// Inserts an unverified submission. The directory mirror is maintained by a DB trigger.
  Future<void> addCredential({
    required String profileId,
    required String registrationNumber,
    required String registrationCouncil,
    String? specialty,
    int? yearsExperience,
    String? documentUrl,
  }) async {
    await _client.from('provider_credentials').insert({
      'profile_id': profileId,
      'registration_number': registrationNumber,
      'registration_council': registrationCouncil,
      'specialty': specialty,
      'years_experience': yearsExperience,
      'document_url': documentUrl,
      'verified': false,
    });
  }
}
