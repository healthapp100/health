import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/enums.dart';
import '../../models/profile.dart';

/// Booking flow: pick a visit type, a time and optionally a reason. Named-provider continuity
/// means this always books against one specific [provider], never an auto-assigned "next
/// available" one, so people see the same clinician from visit to visit.
Future<void> showBookAppointmentSheet(
  BuildContext context,
  WidgetRef ref,
  ProviderDirectoryEntry provider,
) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => _BookAppointmentSheet(provider: provider),
  );
}

class _BookAppointmentSheet extends ConsumerStatefulWidget {
  final ProviderDirectoryEntry provider;
  const _BookAppointmentSheet({required this.provider});

  @override
  ConsumerState<_BookAppointmentSheet> createState() => _BookAppointmentSheetState();
}

class _BookAppointmentSheetState extends ConsumerState<_BookAppointmentSheet> {
  DateTime? _selectedSlot;
  AppointmentMode _mode = AppointmentMode.video;
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  List<DateTime> get _availableSlots {
    final now = DateTime.now();
    return List.generate(6, (i) {
      final day = now.add(Duration(days: i + 1));
      return DateTime(day.year, day.month, day.day, 10, 0);
    });
  }

  Future<bool> _confirm() async {
    if (_selectedSlot == null) return false;
    final reason = _reasonController.text.trim();
    try {
      await ref.read(appointmentServiceProvider).bookAppointment(
            providerId: widget.provider.profileId,
            scheduledAt: _selectedSlot!,
            mode: _mode,
            reason: reason.isEmpty ? null : reason,
          );
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not request the visit. ${humanizeError(e)}')),
        );
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final provider = widget.provider;
    final meta = [
      if (provider.specialty != null) provider.specialty!,
      if (provider.yearsExperience != null) '${provider.yearsExperience} years of experience',
    ].join(' · ');

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Book a visit with ${provider.fullName}', style: theme.textTheme.titleLarge),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(meta, style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted)),
          ],
          const SizedBox(height: 20),
          const Overline('Visit type'),
          const SizedBox(height: 8),
          SegmentedButton<AppointmentMode>(
            segments: const [
              ButtonSegment(value: AppointmentMode.video, label: Text('Video'), icon: Icon(Icons.videocam_outlined)),
              ButtonSegment(value: AppointmentMode.audio, label: Text('Audio'), icon: Icon(Icons.call_outlined)),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 20),
          const Overline('Pick a time'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _availableSlots.map((slot) {
              return ChoiceChip(
                label: Text(DateFormat('EEE d MMM, h:mm a').format(slot)),
                selected: _selectedSlot == slot,
                onSelected: (_) => setState(() => _selectedSlot = slot),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _reasonController,
            maxLength: 200,
            maxLines: 2,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Reason for the visit (optional)',
              hintText: 'For example, review of sugar readings',
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: AnimatedConfirmButton(
              label: 'Request visit',
              successLabel: 'Requested',
              enabled: _selectedSlot != null,
              onPressed: _confirm,
              onSuccessComplete: () {
                if (!mounted) return;
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Visit requested. You will see it here once it is confirmed.')),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
