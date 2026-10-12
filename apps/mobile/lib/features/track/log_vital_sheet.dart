import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/offline/offline_queue_provider.dart';
import '../../core/providers/connectivity_provider.dart';
import '../../core/providers/service_providers.dart';
import '../../core/widgets/design_system.dart';
import '../../models/enums.dart';
import '../../models/vital.dart';

Future<void> showLogVitalSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _LogVitalSheet(),
  );
}

class _LogVitalSheet extends ConsumerStatefulWidget {
  const _LogVitalSheet();

  @override
  ConsumerState<_LogVitalSheet> createState() => _LogVitalSheetState();
}

class _LogVitalSheetState extends ConsumerState<_LogVitalSheet> {
  static const _metrics = {
    VitalMetric.bloodGlucose: ('Blood glucose', 'mg/dL'),
    VitalMetric.systolicBp: ('Systolic blood pressure', 'mmHg'),
    VitalMetric.diastolicBp: ('Diastolic blood pressure', 'mmHg'),
    VitalMetric.weightKg: ('Weight', 'kg'),
    VitalMetric.heartRate: ('Heart rate', 'bpm'),
  };

  String _selectedMetric = VitalMetric.bloodGlucose;
  final _valueController = TextEditingController();

  @override
  void dispose() {
    _valueController.dispose();
    super.dispose();
  }

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _submit() async {
    final value = double.tryParse(_valueController.text.trim());
    if (value == null) {
      _say('Enter the reading as a number.');
      return false;
    }
    final unit = _metrics[_selectedMetric]!.$2;
    final recordedAt = DateTime.now();
    try {
      await ref.read(vitalsServiceProvider).logVital(
            metricType: _selectedMetric,
            value: value,
            unit: unit,
            source: VitalSource.manual,
            recordedAt: recordedAt,
          );
      // No manual invalidation needed: ownVitalsStreamProvider is a Realtime subscription that
      // picks up the new row on its own.
      return true;
    } catch (e) {
      final queue = ref.read(offlineQueueServiceProvider);
      final isOffline = ref.read(isOfflineProvider).valueOrNull ?? false;
      // Only queue for later if the failure actually looks like "no network". A real server
      // error (bad request, RLS denial) queued for retry would just fail identically forever.
      if (queue.isSupported && isOffline) {
        await queue.enqueue(OfflineOp.logVital, {
          'metricType': _selectedMetric,
          'value': value,
          'unit': unit,
          'source': VitalSource.manual.wireValue,
          'recordedAt': recordedAt.toUtc().toIso8601String(),
        });
        if (mounted) {
          _say('Saved on this device. It will sync when you are back online.');
        }
        return true;
      }
      if (mounted) {
        _say('Could not save the reading. Check your connection and try again.');
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add a reading', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedMetric,
              decoration: const InputDecoration(labelText: 'What did you measure'),
              items: _metrics.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value.$1)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedMetric = v ?? _selectedMetric),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _valueController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Reading',
                suffixText: _metrics[_selectedMetric]!.$2,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: AnimatedConfirmButton(
                label: 'Save reading',
                successLabel: 'Saved',
                onPressed: _submit,
                onSuccessComplete: () {
                  if (mounted) Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
