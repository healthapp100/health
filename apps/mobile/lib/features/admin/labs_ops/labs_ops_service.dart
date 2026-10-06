import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/enums.dart';
import '../../../models/lab.dart';
import 'lab_report_files.dart';

const labOrdersPageSize = 25;

/// A lab order plus the patient's display name, fetched with a single embedded join.
class LabOpsOrder {
  final LabOrder order;
  final String patientName;
  const LabOpsOrder(this.order, this.patientName);

  factory LabOpsOrder.fromJson(Map<String, dynamic> json) {
    final patient = json['patient'] as Map<String, dynamic>?;
    final name = (patient?['full_name'] as String?) ?? (patient?['phone'] as String?);
    return LabOpsOrder(LabOrder.fromJson(json), name ?? 'Patient');
  }
}

/// The next status on the happy path, or null once reported/cancelled.
LabOrderStatus? nextLabStatus(LabOrderStatus s) => switch (s) {
      LabOrderStatus.ordered => LabOrderStatus.sampleCollected,
      LabOrderStatus.sampleCollected => LabOrderStatus.inLab,
      LabOrderStatus.inLab => LabOrderStatus.reported,
      LabOrderStatus.reported || LabOrderStatus.cancelled => null,
    };

/// A file chosen for upload, already read into memory (works on web too).
class PickedReportFile {
  final String name;
  final Uint8List bytes;
  const PickedReportFile(this.name, this.bytes);
}

class LabOpsService {
  final SupabaseClient _client;
  const LabOpsService(this._client);

  String get currentUserId => _client.auth.currentUser!.id;

  Future<List<LabOpsOrder>> fetchOrders({
    required int offset,
    LabOrderStatus? status,
  }) async {
    var query =
        _client.from('lab_orders').select('*, patient:profiles!patient_id(full_name, phone)');
    if (status != null) query = query.eq('status', status.wireValue);
    final rows = await query
        .order('created_at', ascending: false)
        .range(offset, offset + labOrdersPageSize - 1);
    return (rows as List<dynamic>)
        .map((r) => LabOpsOrder.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<LabOrder> createOrder({
    required String patientId,
    required String testName,
    DateTime? scheduledAt,
  }) async {
    final row = await _client
        .from('lab_orders')
        .insert({
          'patient_id': patientId,
          'ordered_by': currentUserId,
          'test_name': testName.trim(),
          if (scheduledAt != null) 'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        })
        .select()
        .single();
    return LabOrder.fromJson(row);
  }

  Future<LabOrder> updateStatus(String orderId, LabOrderStatus status) async {
    final row = await _client
        .from('lab_orders')
        .update({'status': status.wireValue})
        .eq('id', orderId)
        .select()
        .single();
    return LabOrder.fromJson(row);
  }

  Future<LabOrder> updateScheduledAt(String orderId, DateTime? scheduledAt) async {
    final row = await _client
        .from('lab_orders')
        .update({'scheduled_at': scheduledAt?.toUtc().toIso8601String()})
        .eq('id', orderId)
        .select()
        .single();
    return LabOrder.fromJson(row);
  }

  Future<List<LabResult>> fetchResults(String orderId) async {
    final rows = await _client
        .from('lab_results')
        .select()
        .eq('lab_order_id', orderId)
        .order('reported_at', ascending: false);
    return (rows as List<dynamic>)
        .map((r) => LabResult.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<String> _upload(LabOrder order, PickedReportFile file) async {
    final problem = validateLabReportFile(file.name, file.bytes.length);
    if (problem != null) throw Exception(problem);
    final path = labReportObjectPath(
      patientId: order.patientId,
      labOrderId: order.id,
      fileName: file.name,
    );
    try {
      await _client.storage.from(labReportsBucket).uploadBinary(
            path,
            file.bytes,
            fileOptions: FileOptions(contentType: labReportContentType(file.name), upsert: false),
          );
    } on StorageException catch (e) {
      throw Exception('Upload failed: ${e.message}');
    }
    return path;
  }

  Future<void> _removeQuietly(String path) async {
    try {
      await _client.storage.from(labReportsBucket).remove([path]);
    } catch (_) {
      // Best effort: an orphaned object is harmless compared with failing the user's action.
    }
  }

  /// Uploads first, then inserts the row (removing the object if the insert fails so no orphan
  /// is left behind), then marks the order reported.
  Future<LabResult> addResult({
    required LabOrder order,
    String? summary,
    PickedReportFile? file,
  }) async {
    final path = file == null ? null : await _upload(order, file);
    final LabResult result;
    try {
      final trimmed = summary?.trim();
      final row = await _client
          .from('lab_results')
          .insert({
            'lab_order_id': order.id,
            'patient_id': order.patientId,
            'result_summary': (trimmed == null || trimmed.isEmpty) ? null : trimmed,
            'result_file_url': path,
          })
          .select()
          .single();
      result = LabResult.fromJson(row);
    } catch (e) {
      if (path != null) await _removeQuietly(path);
      rethrow;
    }
    if (order.status != LabOrderStatus.reported) {
      try {
        await updateStatus(order.id, LabOrderStatus.reported);
      } catch (e) {
        throw Exception('Result saved, but the order status could not be set to reported. $e');
      }
    }
    return result;
  }

  Future<LabResult> replaceFile({
    required LabOrder order,
    required LabResult result,
    required PickedReportFile file,
  }) async {
    final path = await _upload(order, file);
    final LabResult updated;
    try {
      final row = await _client
          .from('lab_results')
          .update({'result_file_url': path})
          .eq('id', result.id)
          .select()
          .single();
      updated = LabResult.fromJson(row);
    } catch (e) {
      await _removeQuietly(path);
      rethrow;
    }
    final old = result.resultFileUrl;
    if (old != null && !isLegacyReportUrl(old)) await _removeQuietly(old);
    return updated;
  }

  Future<void> deleteResult(LabResult result) async {
    await _client.from('lab_results').delete().eq('id', result.id);
    final old = result.resultFileUrl;
    if (old != null && !isLegacyReportUrl(old)) await _removeQuietly(old);
  }

  Future<void> openReport(String stored) => openLabReport(_client, stored);
}
