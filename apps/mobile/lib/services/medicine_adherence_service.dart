import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase/supabase_client.dart';
import '../models/meal_plan.dart';

/// Dose-by-dose record behind medicine reminders (public.medicine_dose_logs).
/// A dose is identified by (reminder id, scheduled time); the table is unique on that pair, so
/// marking the same dose twice replaces the earlier answer instead of adding a second row.

const _weekdayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// One recorded answer for a dose.
class DoseLog {
  final String reminderId;
  final DateTime scheduledFor;
  final bool taken; // false means skipped
  final DateTime recordedAt;

  const DoseLog({
    required this.reminderId,
    required this.scheduledFor,
    required this.taken,
    required this.recordedAt,
  });

  factory DoseLog.fromJson(Map<String, dynamic> json) => DoseLog(
        reminderId: json['reminder_id'] as String,
        scheduledFor: DateTime.parse(json['scheduled_for'] as String).toLocal(),
        taken: json['status'] == 'taken',
        recordedAt: DateTime.parse(
          (json['recorded_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
        ).toLocal(),
      );
}

/// A dose that is due on a given day, with the answer given so far (if any).
class DoseItem {
  final MedicineReminder reminder;
  final DateTime scheduledFor;
  final DoseLog? log;

  const DoseItem({required this.reminder, required this.scheduledFor, this.log});

  bool get taken => log != null && log!.taken;
  bool get skipped => log != null && !log!.taken;
  bool get answered => log != null;
  bool isOverdue(DateTime now) => !answered && scheduledFor.isBefore(now);
}

bool _sameInstant(DateTime a, DateTime b) => a.millisecondsSinceEpoch == b.millisecondsSinceEpoch;

/// Parses a 24 hour "HH:mm" string. Returns null when it is not a valid time.
({int hour, int minute})? parseDoseTime(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
  return (hour: h, minute: m);
}

/// Every dose a reminder schedules on [day] (local time), earliest first.
List<DateTime> dosesOnDay(MedicineReminder reminder, DateTime day) {
  final key = _weekdayKeys[day.weekday - 1];
  final times = <DateTime>{};
  for (final entry in reminder.schedule) {
    if (!entry.days.contains(key)) continue;
    final t = parseDoseTime(entry.time);
    if (t == null) continue;
    times.add(DateTime(day.year, day.month, day.day, t.hour, t.minute));
  }
  return times.toList()..sort();
}

/// Today's doses across active reminders, matched with their logs, earliest first.
List<DoseItem> dosesForDay(List<MedicineReminder> reminders, List<DoseLog> logs, DateTime day) {
  final items = <DoseItem>[];
  for (final r in reminders.where((r) => r.active)) {
    for (final when in dosesOnDay(r, day)) {
      DoseLog? match;
      for (final l in logs) {
        if (l.reminderId == r.id && _sameInstant(l.scheduledFor, when)) {
          match = l;
          break;
        }
      }
      items.add(DoseItem(reminder: r, scheduledFor: when, log: match));
    }
  }
  items.sort((a, b) => a.scheduledFor.compareTo(b.scheduledFor));
  return items;
}

/// The next dose at or after [now] within the coming week, or null when nothing is scheduled.
DateTime? nextDoseTime(MedicineReminder reminder, DateTime now) {
  for (var i = 0; i < 8; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    for (final when in dosesOnDay(reminder, day)) {
      if (!when.isBefore(now)) return when;
    }
  }
  return null;
}

/// Seven days of adherence for one reminder, oldest first, ending today.
class WeekAdherence {
  /// One entry per day: true when every dose scheduled that day was taken.
  final List<bool> taken;

  /// One entry per day: true when the reminder had any dose scheduled that day.
  final List<bool> scheduled;

  const WeekAdherence({required this.taken, required this.scheduled});

  int get takenDays => taken.where((t) => t).length;
  int get scheduledDays => scheduled.where((s) => s).length;

  /// "5 of 7 days taken", or a plain sentence when nothing was scheduled.
  String get label {
    if (scheduledDays == 0) return 'No doses scheduled this week';
    return '$takenDays of $scheduledDays days taken';
  }
}

WeekAdherence weekAdherence(
  MedicineReminder reminder,
  List<DoseLog> logs,
  DateTime now, {
  int days = 7,
}) {
  final taken = <bool>[];
  final scheduled = <bool>[];
  for (var i = days - 1; i >= 0; i--) {
    final day = DateTime(now.year, now.month, now.day - i);
    final doses = dosesOnDay(reminder, day);
    scheduled.add(doses.isNotEmpty);
    final allTaken = doses.isNotEmpty &&
        doses.every((when) => logs.any(
              (l) => l.reminderId == reminder.id && l.taken && _sameInstant(l.scheduledFor, when),
            ),
        );
    taken.add(allTaken);
  }
  return WeekAdherence(taken: taken, scheduled: scheduled);
}

/// Plain summary across reminders.
String adherenceSummary(List<WeekAdherence> weeks) {
  var total = 0;
  var taken = 0;
  for (final w in weeks) {
    total += w.scheduledDays;
    taken += w.takenDays;
  }
  if (total == 0) return 'No doses were scheduled in the last 7 days.';
  return 'Across your medicines you took every dose on $taken of $total medicine days this week.';
}

/// Reads and writes dose logs. Failures are thrown as [DoseSaveException] with a sentence that
/// is safe to show, so a lost connection is never a silent no-op.
class MedicineAdherenceService {
  final SupabaseClient _client;
  const MedicineAdherenceService(this._client);

  String get _patientId => _client.auth.currentUser!.id;

  Stream<List<DoseLog>> watchLogs() {
    return _client
        .from('medicine_dose_logs')
        .stream(primaryKey: ['id'])
        .eq('patient_id', _patientId)
        .order('scheduled_for', ascending: false)
        .limit(400)
        .map((rows) => rows.map(DoseLog.fromJson).toList());
  }

  Future<void> markTaken(String reminderId, DateTime scheduledFor) =>
      _write(reminderId, scheduledFor, 'taken');

  Future<void> markSkipped(String reminderId, DateTime scheduledFor) =>
      _write(reminderId, scheduledFor, 'skipped');

  Future<void> undo(String reminderId, DateTime scheduledFor) async {
    try {
      await _client
          .from('medicine_dose_logs')
          .delete()
          .eq('patient_id', _patientId)
          .eq('reminder_id', reminderId)
          .eq('scheduled_for', scheduledFor.toUtc().toIso8601String());
    } catch (_) {
      throw const DoseSaveException();
    }
  }

  Future<void> _write(String reminderId, DateTime scheduledFor, String status) async {
    try {
      await _client.from('medicine_dose_logs').upsert({
        'patient_id': _patientId,
        'reminder_id': reminderId,
        'scheduled_for': scheduledFor.toUtc().toIso8601String(),
        'status': status,
        'recorded_at': DateTime.now().toUtc().toIso8601String(),
      },
          onConflict: 'reminder_id,scheduled_for',
      );
    } catch (_) {
      throw const DoseSaveException();
    }
  }
}

class DoseSaveException implements Exception {
  const DoseSaveException();
  @override
  String toString() => 'Could not save that dose. Check your connection and try again.';
}

final medicineAdherenceServiceProvider =
    Provider((ref) => MedicineAdherenceService(ref.watch(supabaseClientProvider)));

final doseLogsStreamProvider = StreamProvider.autoDispose<List<DoseLog>>((ref) {
  return ref.watch(medicineAdherenceServiceProvider).watchLogs();
});
