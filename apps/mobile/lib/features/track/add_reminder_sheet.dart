import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../models/meal_plan.dart';

const _allDays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

Future<void> showAddReminderSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _AddReminderSheet(),
  );
}

class _AddReminderSheet extends ConsumerStatefulWidget {
  const _AddReminderSheet();

  @override
  ConsumerState<_AddReminderSheet> createState() => _AddReminderSheetState();
}

class _AddReminderSheetState extends ConsumerState<_AddReminderSheet> {
  final _nameController = TextEditingController();
  final _dosageController = TextEditingController();
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);

  @override
  void dispose() {
    _nameController.dispose();
    _dosageController.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _say('Enter the medicine name.');
      return false;
    }
    try {
      final timeString =
          '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
      await ref.read(medicineReminderServiceProvider).addReminder(
            MedicineReminder(
              id: '',
              patientId: '',
              medicineName: name,
              dosage: _dosageController.text.trim().isEmpty ? null : _dosageController.text.trim(),
              schedule: [MedicineScheduleEntry(time: timeString, days: _allDays)],
              active: true,
            ),
          );
      // No manual invalidation needed: ownRemindersStreamProvider is a Realtime subscription.
      return true;
    } catch (e) {
      if (mounted) {
        _say('Could not save the reminder. Check your connection and try again.');
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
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
            Text('Add a reminder', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              autofocus: true,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Medicine name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dosageController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Dose (optional)',
                hintText: 'For example 500 mg',
              ),
            ),
            const SizedBox(height: 12),
            HoverSurface(
              onTap: _pickTime,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              borderRadius: BorderRadius.circular(10),
              semanticLabel: 'Reminder time, ${_time.format(context)}. Change time',
              child: Row(
                children: [
                  Expanded(child: Text('Remind me every day at', style: theme.textTheme.bodyMedium)),
                  Text(_time.format(context), style: theme.textTheme.titleMedium),
                  const SizedBox(width: 8),
                  Icon(Icons.expand_more, size: 20, color: p.inkMuted),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: AnimatedConfirmButton(
                label: 'Save reminder',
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
