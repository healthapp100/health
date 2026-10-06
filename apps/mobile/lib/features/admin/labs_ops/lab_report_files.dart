import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Name of the private storage bucket that holds lab report files (migration 0020).
const labReportsBucket = 'lab-reports';

/// Signed links are deliberately short-lived; the report is fetched immediately after signing.
const labReportSignedUrlSeconds = 60;

const labReportMaxBytes = 10 * 1024 * 1024;
const labReportExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

/// Whether [stored] is a legacy absolute link rather than a storage object path.
bool isLegacyReportUrl(String stored) {
  final lower = stored.trim().toLowerCase();
  return lower.startsWith('http://') || lower.startsWith('https://');
}

/// MIME type for an allowed report extension, or null when the extension is not allowed.
String? labReportContentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return null;
  return switch (fileName.substring(dot + 1).toLowerCase()) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    _ => null,
  };
}

/// Returns a human-readable problem with a candidate file, or null when it is acceptable.
String? validateLabReportFile(String fileName, int sizeBytes) {
  if (labReportContentType(fileName) == null) {
    return 'Only PDF, JPG or PNG files can be attached.';
  }
  if (sizeBytes <= 0) return 'That file is empty.';
  if (sizeBytes > labReportMaxBytes) return 'File is too large. The limit is 10 MB.';
  return null;
}

/// Reduces a file name to characters that are safe in a storage object key.
String sanitizeReportFileName(String fileName) {
  var name = fileName.split(RegExp(r'[\\/]')).last.trim();
  name = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  name = name.replaceAll(RegExp(r'\.{2,}'), '.').replaceAll(RegExp(r'^[._]+'), '');
  if (name.length > 80) {
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 && name.length - dot <= 6 ? name.substring(dot) : '';
    name = name.substring(0, 80 - ext.length) + ext;
  }
  return name.isEmpty ? 'report' : name;
}

/// `{patient_id}/{lab_order_id}/{timestamp}_{sanitized filename}`.
String labReportObjectPath({
  required String patientId,
  required String labOrderId,
  required String fileName,
  DateTime? now,
}) {
  final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
  return '$patientId/$labOrderId/${ts}_${sanitizeReportFileName(fileName)}';
}

/// Turns a stored `lab_results.result_file_url` into an openable [Uri]: a legacy http(s) link is
/// used as-is, anything else is treated as a path in the private bucket and signed for 60 s.
Future<Uri> resolveLabReportUri(SupabaseClient client, String stored) async {
  final value = stored.trim();
  if (isLegacyReportUrl(value)) return Uri.parse(value);
  final signed = await client.storage
      .from(labReportsBucket)
      .createSignedUrl(value, labReportSignedUrlSeconds);
  return Uri.parse(signed);
}

/// Resolves and opens a report. Throws a readable [Exception] on failure.
Future<void> openLabReport(SupabaseClient client, String stored) async {
  final Uri uri;
  try {
    uri = await resolveLabReportUri(client, stored);
  } on StorageException catch (e) {
    throw Exception('Could not get a secure link to the report (${e.message}).');
  } catch (e) {
    throw Exception('Could not get a secure link to the report. $e');
  }
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened) throw Exception('Could not open the report on this device.');
}
