import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase/supabase_client.dart';

/// Emergency contacts and the medical ID (public.emergency_contacts, public.medical_ids).
/// Both tables are readable only by the patient and their care team.

const maxEmergencyContacts = 3;
const medicalIdTextLimit = 500;
const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

final _phonePattern = RegExp(r'^\+?[0-9 ()\-]{6,20}$');

/// Matches the database rule on emergency_contacts.phone.
bool isValidEmergencyPhone(String phone) => _phonePattern.hasMatch(phone.trim());

/// A tel: link holding only digits and a leading plus, or null when the number is not valid.
Uri? telUri(String phone) {
  if (!isValidEmergencyPhone(phone)) return null;
  final trimmed = phone.trim();
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  return Uri(scheme: 'tel', path: trimmed.startsWith('+') ? '+$digits' : digits);
}

class EmergencyContact {
  final String id;
  final String name;
  final String phone;
  final String? relationship;

  const EmergencyContact({
    required this.id,
    required this.name,
    required this.phone,
    this.relationship,
  });

  factory EmergencyContact.fromJson(Map<String, dynamic> json) => EmergencyContact(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String,
        relationship: json['relationship'] as String?,
      );
}

class MedicalId {
  final String? bloodGroup;
  final String? allergies;
  final String? conditions;
  final String? currentMedicines;
  final String? notes;

  const MedicalId({
    this.bloodGroup,
    this.allergies,
    this.conditions,
    this.currentMedicines,
    this.notes,
  });

  static String? _clean(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  factory MedicalId.fromJson(Map<String, dynamic> json) {
    final group = _clean(json['blood_group']);
    return MedicalId(
      bloodGroup: group != null && bloodGroups.contains(group) ? group : null,
      allergies: _clean(json['allergies']),
      conditions: _clean(json['conditions']),
      currentMedicines: _clean(json['current_medicines']),
      notes: _clean(json['notes']),
    );
  }

  bool get isEmpty =>
      bloodGroup == null &&
      allergies == null &&
      conditions == null &&
      currentMedicines == null &&
      notes == null;

  bool get withinLimits => [allergies, conditions, currentMedicines, notes]
      .every((t) => t == null || t.length <= medicalIdTextLimit);

  /// Empty text is stored as null.
  Map<String, dynamic> toUpsertJson(String patientId) => {
        'patient_id': patientId,
        'blood_group': bloodGroup,
        'allergies': allergies,
        'conditions': conditions,
        'current_medicines': currentMedicines,
        'notes': notes,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

/// An error whose text is already a sentence a person can read.
class EmergencyException implements Exception {
  final String message;
  const EmergencyException(this.message);
  @override
  String toString() => message;
}

String? _blankToNull(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

class EmergencyService {
  final SupabaseClient _client;
  const EmergencyService(this._client);

  String get _patientId => _client.auth.currentUser!.id;

  Future<List<EmergencyContact>> contacts() async {
    final rows = await _client
        .from('emergency_contacts')
        .select()
        .eq('patient_id', _patientId)
        .order('created_at');
    return (rows as List<dynamic>)
        .map((r) => EmergencyContact.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> addContact({
    required String name,
    required String phone,
    String? relationship,
  }) async {
    try {
      await _client.from('emergency_contacts').insert({
        'patient_id': _patientId,
        'name': name.trim(),
        'phone': phone.trim(),
        'relationship': _blankToNull(relationship),
      });
    } on PostgrestException catch (e) {
      if (e.message.contains('three emergency contacts')) {
        throw const EmergencyException('You can save up to three emergency contacts.');
      }
      rethrow;
    }
  }

  Future<void> updateContact(
    String id, {
    required String name,
    required String phone,
    String? relationship,
  }) async {
    await _client
        .from('emergency_contacts')
        .update({
          'name': name.trim(),
          'phone': phone.trim(),
          'relationship': _blankToNull(relationship),
        })
        .eq('id', id)
        .eq('patient_id', _patientId);
  }

  Future<void> deleteContact(String id) async {
    await _client.from('emergency_contacts').delete().eq('id', id).eq('patient_id', _patientId);
  }

  Future<MedicalId?> medicalId() async {
    final row =
        await _client.from('medical_ids').select().eq('patient_id', _patientId).maybeSingle();
    return row == null ? null : MedicalId.fromJson(row);
  }

  Future<void> saveMedicalId(MedicalId id) async {
    if (!id.withinLimits) {
      throw const EmergencyException('Each box can hold up to 500 characters.');
    }
    await _client.from('medical_ids').upsert(id.toUpsertJson(_patientId), onConflict: 'patient_id');
  }
}

final emergencyServiceProvider =
    Provider((ref) => EmergencyService(ref.watch(supabaseClientProvider)));

final emergencyContactsProvider = FutureProvider.autoDispose<List<EmergencyContact>>((ref) {
  return ref.watch(emergencyServiceProvider).contacts();
});

final medicalIdProvider = FutureProvider.autoDispose<MedicalId?>((ref) {
  return ref.watch(emergencyServiceProvider).medicalId();
});
