import '../../../models/enums.dart';

/// The profile fields the People screens need (never health data).
class PersonSummary {
  final String id;
  final AppRole role;
  final String? fullName;
  final String? phone;
  final String? email;
  final DateTime? createdAt;

  const PersonSummary({
    required this.id,
    required this.role,
    this.fullName,
    this.phone,
    this.email,
    this.createdAt,
  });

  factory PersonSummary.fromJson(Map<String, dynamic> json) => PersonSummary(
        id: json['id'] as String,
        role: AppRole.fromWire(json['role'] as String),
        fullName: json['full_name'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        createdAt:
            json['created_at'] == null ? null : DateTime.tryParse(json['created_at'] as String),
      );

  bool get hasName => (fullName ?? '').trim().isNotEmpty;
  String get displayName => hasName ? fullName!.trim() : (phone ?? email ?? 'Unnamed user');
  String get contactLine =>
      [phone, email].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
}

/// A provider_credentials row joined with its owner's profile.
class ProviderCredential {
  final String profileId;
  final String registrationNumber;
  final String registrationCouncil;
  final String? specialty;
  final int? yearsExperience;
  final bool verified;
  final String? verifiedBy;
  final DateTime? verifiedAt;
  final String? documentUrl;
  final DateTime? createdAt;
  final PersonSummary? profile;

  const ProviderCredential({
    required this.profileId,
    required this.registrationNumber,
    required this.registrationCouncil,
    this.specialty,
    this.yearsExperience,
    this.verified = false,
    this.verifiedBy,
    this.verifiedAt,
    this.documentUrl,
    this.createdAt,
    this.profile,
  });

  factory ProviderCredential.fromJson(Map<String, dynamic> json) {
    // The embed comes back as an object (to-one), but tolerate a single-element list.
    var embedded = json['profiles'];
    if (embedded is List) embedded = embedded.isEmpty ? null : embedded.first;
    return ProviderCredential(
      profileId: json['profile_id'] as String,
      registrationNumber: json['registration_number'] as String? ?? '',
      registrationCouncil: json['registration_council'] as String? ?? '',
      specialty: json['specialty'] as String?,
      yearsExperience: (json['years_experience'] as num?)?.toInt(),
      verified: json['verified'] as bool? ?? false,
      verifiedBy: json['verified_by'] as String?,
      verifiedAt:
          json['verified_at'] == null ? null : DateTime.tryParse(json['verified_at'] as String),
      documentUrl: json['document_url'] as String?,
      createdAt:
          json['created_at'] == null ? null : DateTime.tryParse(json['created_at'] as String),
      profile: embedded is Map<String, dynamic> ? PersonSummary.fromJson(embedded) : null,
    );
  }

  String get displayName => profile?.displayName ?? 'Unknown provider';

  /// The document is only openable when it is an absolute http(s) URL; otherwise it is a storage
  /// path to be shown as text.
  Uri? get documentUri {
    final raw = documentUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }
}

enum VerificationFilter { pending, verified, all }

/// Strips characters that are significant inside a PostgREST `or=(...)` filter or act as
/// wildcards, so typed text can never alter the filter itself.
String sanitizeSearch(String input) => input.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();
