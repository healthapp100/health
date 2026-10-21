import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/messaging/messaging_logic.dart';

/// Text messages for one visit (public.appointment_messages, migration 0021). Rows are append
/// only: the database has no update or delete policy, so this service has neither.
class AppointmentMessageService {
  final SupabaseClient _client;
  const AppointmentMessageService(this._client);

  String? get currentUserId => _client.auth.currentUser?.id;

  Stream<List<ChatMessage>> watch(String appointmentId) {
    return _client
        .from('appointment_messages')
        .stream(primaryKey: ['id'])
        .eq('appointment_id', appointmentId)
        .order('created_at')
        .map((rows) => rows.map(ChatMessage.fromRow).toList());
  }

  /// Returns the stored message id.
  Future<String> send(String appointmentId, String body) async {
    final row = await _client
        .from('appointment_messages')
        .insert({
          'appointment_id': appointmentId,
          'sender_id': currentUserId,
          'body': normalizeBody(body),
        })
        .select('id')
        .single();
    return row['id'] as String;
  }
}
