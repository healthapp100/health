import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notifications/reminder_notification_service.dart';
import '../../core/supabase/supabase_client.dart';
import 'track_providers.dart';

final reminderNotificationServiceProvider =
    Provider<ReminderNotificationService>((ref) => ReminderNotificationService());

/// Keeps the device's scheduled notifications identical to the signed-in user's medicine
/// reminders: re-syncs on every add/toggle/delete (the reminders stream is Realtime) and wipes
/// them on sign-out. main.dart watches this once, like the offline-queue processor.
final reminderNotificationSyncProvider = Provider<void>((ref) {
  final service = ref.read(reminderNotificationServiceProvider);
  // Selecting just the user id means token-refresh events don't re-run the whole sync.
  final userId = ref.watch(
        authStateChangesProvider.select((a) => a.valueOrNull?.session?.user.id),
      ) ??
      ref.read(supabaseClientProvider).auth.currentUser?.id;

  if (userId == null) {
    service.cancelAll();
    return;
  }
  ref.listen(
    ownRemindersStreamProvider,
    (_, next) => next.whenData(service.sync),
    fireImmediately: true,
  );
});
