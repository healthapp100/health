import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';

class ProfileService {
  final SupabaseClient _client;
  const ProfileService(this._client);

  /// Uploads to `avatars/{userId}/{timestamp}.{ext}` (0012's RLS scopes writes to your own
  /// folder) and returns the public URL — the caller still has to save it onto the profile via
  /// [updateOwnProfile]; this method only handles the file, not the profile row.
  Future<String> uploadAvatar(Uint8List bytes, {required String fileExt}) async {
    final userId = _client.auth.currentUser!.id;
    final ext = fileExt.toLowerCase();
    // The bucket only accepts these three types (0020), and 'jpg' is not a valid MIME subtype.
    final contentType = switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw ArgumentError('Please choose a JPG, PNG or WebP image.'),
    };
    final path = '$userId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return _client.storage.from('avatars').getPublicUrl(path);
  }

  /// DPDP right of access: one JSON document of everything held about the signed-in user
  /// (migration 0019's `export_my_data`, which only ever reads the caller's own rows).
  Future<Map<String, dynamic>> exportMyData() async {
    final result = await _client.rpc('export_my_data');
    return Map<String, dynamic>.from(result as Map);
  }

  /// DPDP right to erasure (migration 0019's `delete_my_account`). Irreversible; the server
  /// refuses staff accounts. The caller is responsible for clearing the local session afterwards.
  Future<void> deleteMyAccount() async {
    await _client.rpc('delete_my_account');
  }

  Future<Profile> getOwnProfile() async {
    final userId = _client.auth.currentUser!.id;
    final row = await _client.from('profiles').select().eq('id', userId).single();
    return Profile.fromJson(row);
  }

  Future<void> updateOwnProfile(Profile profile) async {
    final userId = _client.auth.currentUser!.id;
    await _client.from('profiles').update(profile.toUpdateJson()).eq('id', userId);
  }

  /// Public-safe directory (supabase/migrations/0003) — deliberately excludes
  /// registration_number/document_url. Used by the Care tab's "book a provider" flow.
  Future<List<ProviderDirectoryEntry>> getVerifiedProviders({String? roleFilter}) async {
    var query = _client.from('provider_directory').select();
    if (roleFilter != null) {
      query = query.eq('role', roleFilter);
    }
    final rows = await query.order('full_name');
    return (rows as List<dynamic>)
        .map((r) => ProviderDirectoryEntry.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<CareRelationship>> getDependents() async {
    final userId = _client.auth.currentUser!.id;
    final rows = await _client
        .from('care_relationships')
        .select()
        .eq('guardian_profile_id', userId)
        .order('created_at');
    return (rows as List<dynamic>)
        .map((r) => CareRelationship.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> addDependent({
    required String displayName,
    required String relationship,
    String? dependentProfileId,
  }) async {
    final userId = _client.auth.currentUser!.id;
    await _client.from('care_relationships').insert({
      'guardian_profile_id': userId,
      'dependent_display_name': displayName,
      'relationship': relationship,
      if (dependentProfileId != null) 'dependent_profile_id': dependentProfileId,
    });
  }

  Future<void> removeDependent(String careRelationshipId) async {
    final userId = _client.auth.currentUser!.id;
    await _client
        .from('care_relationships')
        .delete()
        .eq('id', careRelationshipId)
        .eq('guardian_profile_id', userId);
  }
}
