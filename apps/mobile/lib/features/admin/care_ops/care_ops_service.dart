import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/enums.dart';
import 'care_ops_logic.dart';
import 'care_ops_models.dart';

/// Staff-side reads/writes for the Care section. Row-level security decides which rows each role
/// can see and change; this class never filters by role itself.
class CareOpsService {
  final SupabaseClient _client;
  const CareOpsService(this._client);

  static const _appointmentSelect =
      '*, patient:profiles!appointments_patient_id_fkey(full_name,phone), '
      'provider:profiles!appointments_provider_id_fkey(full_name)';
  static const _checkInSelect =
      '*, patient:profiles!monitoring_calls_patient_id_fkey(full_name,phone), '
      'coach:profiles!monitoring_calls_coach_id_fkey(full_name)';
  static const _mealPlanSelect = '*, patient:profiles!meal_plans_patient_id_fkey(full_name,phone)';

  // ---- Appointments -------------------------------------------------------------------------

  Future<List<AppointmentRow>> fetchAppointments({AppointmentStatus? status, int offset = 0}) async {
    var query = _client.from('appointments').select(_appointmentSelect);
    if (status != null) query = query.eq('status', status.wireValue);
    final rows = await query
        .order('scheduled_at', ascending: false)
        .range(offset, offset + careOpsPageSize - 1);
    return (rows as List<dynamic>)
        .map((r) => AppointmentRow.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> updateAppointment(String id, Map<String, dynamic> fields) =>
      _updateOne('appointments', id, fields);

  Future<void> createAppointment({
    required String patientId,
    required String providerId,
    required DateTime scheduledAt,
    required AppointmentMode mode,
    String? reason,
    String? callRoomId,
  }) async {
    await _client.from('appointments').insert({
      'patient_id': patientId,
      'provider_id': providerId,
      'scheduled_at': scheduledAt.toUtc().toIso8601String(),
      'mode': mode.wireValue,
      'status': AppointmentStatus.confirmed.wireValue,
      if (reason != null) 'reason': reason,
      if (callRoomId != null) 'call_room_id': callRoomId,
    });
  }

  // ---- Check-ins ----------------------------------------------------------------------------

  Future<List<CheckInRow>> fetchCheckIns({AppointmentStatus? status, int offset = 0}) async {
    var query = _client.from('monitoring_calls').select(_checkInSelect);
    if (status != null) query = query.eq('status', status.wireValue);
    final rows = await query
        .order('scheduled_at', ascending: false)
        .range(offset, offset + careOpsPageSize - 1);
    return (rows as List<dynamic>)
        .map((r) => CheckInRow.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> updateCheckIn(String id, Map<String, dynamic> fields) =>
      _updateOne('monitoring_calls', id, fields);

  Future<void> createCheckIn({
    required String patientId,
    required String coachId,
    required DateTime scheduledAt,
    String? notes,
  }) async {
    await _client.from('monitoring_calls').insert({
      'patient_id': patientId,
      'coach_id': coachId,
      'scheduled_at': scheduledAt.toUtc().toIso8601String(),
      'status': AppointmentStatus.confirmed.wireValue,
      if (notes != null) 'notes': notes,
    });
  }

  // ---- Meal plans ---------------------------------------------------------------------------

  Future<List<MealPlanRow>> fetchMealPlans({int offset = 0}) async {
    final rows = await _client
        .from('meal_plans')
        .select(_mealPlanSelect)
        .order('plan_date', ascending: false)
        .order('created_at', ascending: false)
        .range(offset, offset + careOpsPageSize - 1);
    return (rows as List<dynamic>)
        .map((r) => MealPlanRow.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// One plan per patient per day: writing the same day again replaces it.
  Future<void> upsertMealPlan({
    required String patientId,
    required String createdBy,
    required DateTime planDate,
    String? breakfast,
    String? lunch,
    String? dinner,
    String? notes,
  }) async {
    final saved = await _client
        .from('meal_plans')
        .upsert(
          {
            'patient_id': patientId,
            'created_by': createdBy,
            'plan_date': planDateWire(planDate),
            'breakfast': breakfast,
            'lunch': lunch,
            'dinner': dinner,
            'notes': notes,
          },
          onConflict: 'patient_id,plan_date',
        )
        .select('id');
    if ((saved as List).isEmpty) {
      throw const PostgrestException(message: 'row-level security', code: '42501');
    }
  }

  Future<void> deleteMealPlan(String id) async {
    final deleted = await _client.from('meal_plans').delete().eq('id', id).select('id');
    if ((deleted as List).isEmpty) {
      throw const PostgrestException(message: 'row-level security', code: '42501');
    }
  }

  // ---- Providers ----------------------------------------------------------------------------

  Future<List<ProviderOption>> fetchProviders() async {
    final rows = await _client
        .from('provider_directory')
        .select('profile_id, full_name, role, specialty')
        .order('full_name', ascending: true);
    return (rows as List<dynamic>)
        .map((r) => ProviderOption.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  // ---- Internals ----------------------------------------------------------------------------

  /// Updates one row and fails loudly if RLS matched nothing (PostgREST reports success with zero
  /// rows otherwise, which would look like a save that silently did nothing).
  Future<void> _updateOne(String table, String id, Map<String, dynamic> fields) async {
    final updated = await _client.from(table).update(fields).eq('id', id).select('id');
    if ((updated as List).isEmpty) {
      throw const PostgrestException(message: 'row-level security', code: '42501');
    }
  }
}
