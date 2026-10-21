import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase/supabase_client.dart';
import '../../services/appointment_message_service.dart';
import 'messaging_logic.dart';

final appointmentMessageServiceProvider = Provider<AppointmentMessageService>((ref) {
  return AppointmentMessageService(ref.watch(supabaseClientProvider));
});

/// Realtime messages for one visit. Riverpod cancels the subscription when the screen closes.
final appointmentMessagesProvider =
    StreamProvider.autoDispose.family<List<ChatMessage>, String>((ref, appointmentId) {
  return ref.watch(appointmentMessageServiceProvider).watch(appointmentId);
});
