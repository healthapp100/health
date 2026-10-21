import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/models/meal_plan.dart';
import 'package:healthcare_platform/services/emergency_service.dart';
import 'package:healthcare_platform/services/medicine_adherence_service.dart';

const _all = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

MedicineReminder _reminder({List<String> days = _all, String time = '08:00'}) => MedicineReminder(
      id: 'r1',
      patientId: 'p',
      medicineName: 'Metformin',
      schedule: [MedicineScheduleEntry(time: time, days: days)],
      active: true,
    );

DoseLog _log(DateTime when, {bool taken = true}) => DoseLog(
      reminderId: 'r1',
      scheduledFor: when,
      taken: taken,
      recordedAt: when,
    );

void main() {
  // 2026-10-21 is a Wednesday.
  final now = DateTime(2026, 10, 21, 10, 0);

  group('next dose', () {
    test('later today when the time has not passed', () {
      expect(nextDoseTime(_reminder(time: '18:30'), now), DateTime(2026, 10, 21, 18, 30));
    });

    test('tomorrow when today has passed', () {
      expect(nextDoseTime(_reminder(), now), DateTime(2026, 10, 22, 8, 0));
    });

    test('skips days that are not scheduled', () {
      expect(nextDoseTime(_reminder(days: ['mon']), now), DateTime(2026, 10, 26, 8, 0));
    });

    test('ignores a malformed time', () {
      expect(nextDoseTime(_reminder(time: '8am'), now), isNull);
    });
  });

  group('doses and adherence', () {
    test('dosesForDay matches logs and flags overdue', () {
      final r = _reminder();
      final items = dosesForDay([r], [_log(DateTime(2026, 10, 21, 8, 0))], now);
      expect(items, hasLength(1));
      expect(items.first.taken, isTrue);
      final open = dosesForDay([r], const [], now).first;
      expect(open.isOverdue(now), isTrue);
    });

    test('counts days where every dose was taken', () {
      final r = _reminder();
      final logs = [
        for (var i = 0; i < 5; i++) _log(DateTime(2026, 10, 21 - i, 8, 0)),
        _log(DateTime(2026, 10, 15, 8, 0), taken: false),
      ];
      final w = weekAdherence(r, logs, now);
      expect(w.takenDays, 5);
      expect(w.scheduledDays, 7);
      expect(w.label, '5 of 7 days taken');
      expect(w.taken.last, isTrue);
    });

    test('a day with two doses needs both', () {
      const r = MedicineReminder(
        id: 'r1',
        patientId: 'p',
        medicineName: 'X',
        schedule: [
          MedicineScheduleEntry(time: '08:00', days: _all),
          MedicineScheduleEntry(time: '20:00', days: _all),
        ],
        active: true,
      );
      final w = weekAdherence(r, [_log(DateTime(2026, 10, 21, 8, 0))], now);
      expect(w.takenDays, 0);
    });

    test('summary with nothing scheduled', () {
      expect(
        weekAdherence(_reminder(days: const []), const [], now).label,
          'No doses scheduled this week',
      );
    });
  });

  group('phone validation', () {
    test('accepts forms the database accepts', () {
      expect(isValidEmergencyPhone('+91 98765 43210'), isTrue);
      expect(isValidEmergencyPhone('(044) 2345-6789'), isTrue);
    });

    test('rejects letters, short and long numbers', () {
      expect(isValidEmergencyPhone('12345'), isFalse);
      expect(isValidEmergencyPhone('call mum'), isFalse);
      expect(isValidEmergencyPhone('1' * 21), isFalse);
    });

    test('tel uri keeps digits and a leading plus only', () {
      expect(telUri('+91 98765-43210').toString(), 'tel:+919876543210');
      expect(telUri('abc'), isNull);
    });
  });

  group('medical id', () {
    test('parses, trims and drops blanks and unknown blood groups', () {
      final id = MedicalId.fromJson({
        'blood_group': 'Z+',
        'allergies': '  Penicillin ',
        'conditions': '   ',
      });
      expect(id.bloodGroup, isNull);
      expect(id.allergies, 'Penicillin');
      expect(id.conditions, isNull);
      expect(id.isEmpty, isFalse);
      expect(const MedicalId().isEmpty, isTrue);
    });

    test('keeps a valid blood group and enforces the 500 limit', () {
      expect(MedicalId.fromJson({'blood_group': 'AB-'}).bloodGroup, 'AB-');
      expect(MedicalId(notes: 'a' * 501).withinLimits, isFalse);
      expect(MedicalId(notes: 'a' * 500).withinLimits, isTrue);
    });
  });
}
