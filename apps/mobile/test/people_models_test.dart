import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/features/admin/people/people_models.dart';
import 'package:healthcare_platform/models/enums.dart';

void main() {
  test('ProviderCredential parses embedded profile and document uri', () {
    final c = ProviderCredential.fromJson({
      'profile_id': 'p1',
      'registration_number': 'R1',
      'registration_council': 'NMC',
      'years_experience': 5,
      'verified': false,
      'document_url': 'https://example.com/a.pdf',
      'profiles': {'id': 'p1', 'role': 'doctor', 'full_name': 'Dr A'},
    });
    expect(c.profile?.role, AppRole.doctor);
    expect(c.documentUri, isNotNull);
    expect(c.yearsExperience, 5);
  });

  test('storage path is not a launchable uri', () {
    final c = ProviderCredential.fromJson({
      'profile_id': 'p1',
      'registration_number': 'R1',
      'registration_council': 'NMC',
      'document_url': 'credentials/p1/cert.pdf',
    });
    expect(c.documentUri, isNull);
    expect(c.profile, isNull);
  });

  test('sanitizeSearch strips PostgREST syntax characters', () {
    expect(sanitizeSearch('a,b(c)%*\\d'), 'a b c    d');
  });
}
