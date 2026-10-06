import 'package:intl/intl.dart';

import '../../../models/enums.dart';

/// Rows fetched per page on every Care list.
const careOpsPageSize = 25;

/// The only status moves staff may make (mirrors the lifecycle in BLUEPRINT.md §3.2). Terminal
/// states (completed, cancelled, no_show) have no way out.
List<AppointmentStatus> allowedNextStatuses(AppointmentStatus from) => switch (from) {
      AppointmentStatus.requested => [AppointmentStatus.confirmed, AppointmentStatus.cancelled],
      AppointmentStatus.confirmed => [
          AppointmentStatus.inProgress,
          AppointmentStatus.completed,
          AppointmentStatus.noShow,
          AppointmentStatus.cancelled,
        ],
      AppointmentStatus.inProgress => [AppointmentStatus.completed],
      AppointmentStatus.completed ||
      AppointmentStatus.cancelled ||
      AppointmentStatus.noShow =>
        const [],
    };

/// Cancelling or marking a no-show cannot be undone, so the UI asks first.
bool statusNeedsConfirmation(AppointmentStatus to) =>
    to == AppointmentStatus.cancelled || to == AppointmentStatus.noShow;

/// Validates the meeting link/room staff give the patient. Empty is allowed (no link yet).
/// Returns an error message, or null when valid.
String? validateMeetingLink(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || text.contains(' ')) {
    return 'Enter a valid https:// link';
  }
  return null;
}

/// Empty/blank text becomes null so a cleared field clears the column.
String? blankToNull(String? value) {
  final text = (value ?? '').trim();
  return text.isEmpty ? null : text;
}

/// `yyyy-MM-dd` for a Postgres `date` column (no time zone shift).
String planDateWire(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

/// Maps a thrown error to something a staff member can act on. [rlsMessage] overrides the text
/// shown when row-level security rejected the write.
String careOpsErrorMessage(Object error, {String? rlsMessage}) {
  final code = _errorField(error, 'code');
  final message = _errorField(error, 'message');
  final rejected = code == '42501' || (message?.contains('row-level security') ?? false);
  if (rejected) {
    if (rlsMessage != null) return rlsMessage;
    // Guard triggers raise readable messages with 42501; the generic RLS text is not readable.
    if (message != null && !message.contains('row-level security')) return message;
    return 'You do not have permission to do that.';
  }
  if (message != null && message.isNotEmpty) return message;
  return 'Something went wrong. Please try again.';
}

String? _errorField(Object error, String field) {
  try {
    final dynamic e = error;
    final value = field == 'code' ? e.code : e.message;
    return value?.toString();
  } catch (_) {
    return null;
  }
}
