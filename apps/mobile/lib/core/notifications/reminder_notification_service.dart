import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../models/meal_plan.dart';

/// Schedules the on-device weekly notifications behind Medicine Reminders. Local notifications
/// (not push) on purpose: they fire with no network, no server and no Firebase project, which is
/// what a medicine-adherence reminder needs. Native only — the web build has no equivalent
/// scheduler, so every method is a safe no-op there.
///
/// Every notification this service schedules carries a payload starting with [_payloadPrefix],
/// so it can cancel and rebuild exactly its own set without touching anything else that might be
/// scheduled in future (seminar reminders etc.).
class ReminderNotificationService {
  static const _payloadPrefix = 'med:';
  static const _channelId = 'medicine_reminders';
  static const _dayIndex = {'mon': 1, 'tue': 2, 'wed': 3, 'thu': 4, 'fri': 5, 'sat': 6, 'sun': 7};

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionRequested = false;

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> _ensureInitialized() async {
    if (_initialized || !isSupported) return;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // Falls back to UTC, which would fire reminders at the wrong wall-clock time; India has a
      // single zone so this only matters for a device with an unrecognized zone id.
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialized = true;
  }

  /// Asks the OS for notification permission once per app run (Android 13+ and iOS both gate
  /// notifications behind a runtime prompt). Returns whether notifications are allowed.
  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    await _ensureInitialized();
    _permissionRequested = true;
    if (Platform.isAndroid) {
      final android =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Rebuilds the schedule so it matches [reminders] exactly: cancels everything this service
  /// previously scheduled, then schedules one weekly-repeating notification per
  /// (active reminder × time × weekday). Idempotent, so it is safe to call on every change.
  Future<void> sync(List<MedicineReminder> reminders) async {
    if (!isSupported) return;
    await _ensureInitialized();
    await cancelAll();

    final active = reminders.where((r) => r.active).toList();
    if (active.isEmpty) return;
    if (!_permissionRequested) await requestPermission();

    for (final reminder in active) {
      for (var entryIndex = 0; entryIndex < reminder.schedule.length; entryIndex++) {
        final entry = reminder.schedule[entryIndex];
        final parts = entry.time.split(':');
        if (parts.length != 2) continue;
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        if (hour == null || minute == null) continue;

        for (final day in entry.days) {
          final weekday = _dayIndex[day];
          if (weekday == null) continue;
          await _plugin.zonedSchedule(
            _notificationId(reminder.id, entryIndex, weekday),
            'Time for ${reminder.medicineName}',
            reminder.dosage == null ? 'Your scheduled medicine reminder.' : 'Dosage: ${reminder.dosage}',
            _nextOccurrence(weekday, hour, minute),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                _channelId,
                'Medicine reminders',
                channelDescription: 'Reminders to take your medicine on schedule.',
                importance: Importance.high,
                priority: Priority.high,
              ),
              iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
            ),
            // Inexact on purpose: exact alarms need SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM, which
            // Google Play restricts to alarm-clock and calendar apps. Delivery can drift by a few
            // minutes under Doze, which is acceptable for a daily adherence nudge.
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            payload: '$_payloadPrefix${reminder.id}',
          );
        }
      }
    }
  }

  /// Removes every reminder notification this service owns. Called on sign-out so a medicine
  /// name never pops up on a shared device for the next person who uses it.
  Future<void> cancelAll() async {
    if (!isSupported) return;
    await _ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    for (final request in pending) {
      if (request.payload?.startsWith(_payloadPrefix) ?? false) {
        await _plugin.cancel(request.id);
      }
    }
  }

  tz.TZDateTime _nextOccurrence(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var date = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (date.weekday != weekday || !date.isAfter(now)) {
      date = date.add(const Duration(days: 1));
    }
    return date;
  }

  // Stable 31-bit id so re-syncing replaces rather than duplicates a notification.
  int _notificationId(String reminderId, int entryIndex, int weekday) {
    return Object.hash(reminderId, entryIndex, weekday) & 0x7fffffff;
  }
}
