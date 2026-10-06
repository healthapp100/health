import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/features/admin/care_ops/care_ops_logic.dart';
import 'package:healthcare_platform/models/enums.dart';

void main() {
  group('allowedNextStatuses', () {
    test('follows the legal lifecycle', () {
      expect(
        allowedNextStatuses(AppointmentStatus.requested),
        [AppointmentStatus.confirmed, AppointmentStatus.cancelled],
      );
      expect(allowedNextStatuses(AppointmentStatus.inProgress), [AppointmentStatus.completed]);
      expect(
        allowedNextStatuses(AppointmentStatus.confirmed),
        containsAll([AppointmentStatus.noShow, AppointmentStatus.completed]),
      );
    });

    test('terminal states have no transitions', () {
      for (final s in [
        AppointmentStatus.completed,
        AppointmentStatus.cancelled,
        AppointmentStatus.noShow,
      ]) {
        expect(allowedNextStatuses(s), isEmpty);
      }
    });

    test('cancel and no-show need confirmation', () {
      expect(statusNeedsConfirmation(AppointmentStatus.cancelled), isTrue);
      expect(statusNeedsConfirmation(AppointmentStatus.noShow), isTrue);
      expect(statusNeedsConfirmation(AppointmentStatus.completed), isFalse);
    });
  });

  group('validateMeetingLink', () {
    test('accepts empty and https links', () {
      expect(validateMeetingLink(''), isNull);
      expect(validateMeetingLink(null), isNull);
      expect(validateMeetingLink(' https://meet.example.com/abc '), isNull);
    });

    test('rejects other schemes and junk', () {
      expect(validateMeetingLink('http://meet.example.com'), isNotNull);
      expect(validateMeetingLink('room-123'), isNotNull);
      expect(validateMeetingLink('https://'), isNotNull);
      expect(validateMeetingLink('https://a b.com'), isNotNull);
    });
  });

  test('blankToNull and planDateWire', () {
    expect(blankToNull('  '), isNull);
    expect(blankToNull(' hi '), 'hi');
    expect(planDateWire(DateTime(2026, 3, 5)), '2026-03-05');
  });
}
