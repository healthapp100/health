import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/design_system.dart';
import '../../../models/enums.dart';
import '../../profile/profile_providers.dart';
import '../shared/patient_picker.dart';
import 'care_ops_logic.dart';
import 'care_ops_models.dart';
import 'care_ops_providers.dart';
import 'care_ops_widgets.dart';

final _whenFormat = DateFormat('EEE, d MMM y · h:mm a');

Future<void> _refresh(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(careCheckInsProvider.notifier).refresh();
  } catch (e) {
    if (context.mounted) showCareError(context, e);
  }
}

class CheckInsTab extends ConsumerWidget {
  const CheckInsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(careCheckInsProvider);
    final filter = ref.watch(checkInStatusFilterProvider);
    final notifier = ref.read(careCheckInsProvider.notifier);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            builder: (_) => const _CreateCheckInSheet(),
          );
          if (created == true && context.mounted) await _refresh(context, ref);
        },
        icon: const Icon(Icons.add),
        label: const Text('New check-in'),
      ),
      body: Column(
        children: [
          StatusFilterBar(
            selected: filter,
            onChanged: (s) => ref.read(checkInStatusFilterProvider.notifier).state = s,
          ),
          Expanded(
            child: PagedListBody<CheckInRow>(
              value: value,
              onRefresh: notifier.refresh,
              onLoadMore: notifier.loadMore,
              emptyIcon: Icons.phone_callback_outlined,
              emptyTitle: 'No check-ins',
              emptySubtitle: filter == null ? null : 'Nothing with this status.',
              itemBuilder: (context, row, index) => AnimatedListEntry(
                index: index,
                child: _CheckInCard(row: row),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckInCard extends ConsumerWidget {
  final CheckInRow row;
  const _CheckInCard({required this.row});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = row.call;
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final changed = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            builder: (_) => _CheckInDetailSheet(row: row),
          );
          if (changed == true && context.mounted) await _refresh(context, ref);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row.patientLabel,
                      style: theme.textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: appointmentStatusLabel(c.status),
                    tone: appointmentStatusTone(c.status),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Coach: ${row.coachLabel}', style: theme.textTheme.bodyMedium),
              Text(_whenFormat.format(c.scheduledAt.toLocal()), style: theme.textTheme.bodyMedium),
              if ((c.notes ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  c.notes!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckInDetailSheet extends ConsumerStatefulWidget {
  final CheckInRow row;
  const _CheckInDetailSheet({required this.row});

  @override
  ConsumerState<_CheckInDetailSheet> createState() => _CheckInDetailSheetState();
}

class _CheckInDetailSheetState extends ConsumerState<_CheckInDetailSheet> {
  late final TextEditingController _notes;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _notes = TextEditingController(text: widget.row.call.notes ?? '');
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _changeStatus(AppointmentStatus to) async {
    if (statusNeedsConfirmation(to)) {
      final cancelling = to == AppointmentStatus.cancelled;
      final ok = await confirmCareAction(
        context,
        title: cancelling ? 'Cancel check-in?' : 'Mark as no-show?',
        message: cancelling
            ? 'The patient will see this check-in as cancelled. This cannot be undone.'
            : 'The patient will be recorded as not having attended. This cannot be undone.',
        confirmLabel: cancelling ? 'Cancel check-in' : 'Mark no-show',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(careOpsServiceProvider)
          .updateCheckIn(widget.row.call.id, {'status': to.wireValue});
      if (!mounted) return;
      showCareMessage(context, 'Marked ${appointmentStatusLabel(to).toLowerCase()}.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showCareError(context, e);
    }
  }

  Future<bool> _save() async {
    try {
      await ref
          .read(careOpsServiceProvider)
          .updateCheckIn(widget.row.call.id, {'notes': blankToNull(_notes.text)});
      return true;
    } catch (e) {
      if (mounted) showCareError(context, e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final c = row.call;
    final theme = Theme.of(context);
    return CareSheetFrame(
      title: row.patientLabel,
      children: [
        Row(
          children: [
            StatusChip(
              label: appointmentStatusLabel(c.status),
              tone: appointmentStatusTone(c.status),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _whenFormat.format(c.scheduledAt.toLocal()),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('Coach: ${row.coachLabel}'),
        if ((row.patientPhone ?? '').isNotEmpty) Text('Patient phone: ${row.patientPhone}'),
        const SizedBox(height: 16),
        Text('Change status', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        StatusActions(current: c.status, busy: _busy, onPick: _changeStatus),
        const SizedBox(height: 16),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Notes',
            prefixIcon: Icon(Icons.notes_outlined),
          ),
        ),
        const SizedBox(height: 16),
        AnimatedConfirmButton(
          label: 'Save notes',
          successLabel: 'Saved',
          enabled: !_busy,
          onPressed: _save,
          onSuccessComplete: () {
            if (mounted) Navigator.of(context).pop(true);
          },
        ),
      ],
    );
  }
}

class _CreateCheckInSheet extends ConsumerStatefulWidget {
  const _CreateCheckInSheet();

  @override
  ConsumerState<_CreateCheckInSheet> createState() => _CreateCheckInSheetState();
}

class _CreateCheckInSheetState extends ConsumerState<_CreateCheckInSheet> {
  final _notes = TextEditingController();
  PatientSummary? _patient;
  ProviderOption? _coach;
  DateTime? _when;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<bool> _submit(bool isAdmin) async {
    final patient = _patient;
    final when = _when;
    final own = ref.read(ownProfileProvider).valueOrNull;
    final coachId = isAdmin ? _coach?.id : own?.id;
    if (patient == null || when == null || coachId == null) {
      showCareMessage(
        context,
        isAdmin ? 'Choose a patient, a coach and a time.' : 'Choose a patient and a time.',
      );
      return false;
    }
    if (!when.isAfter(DateTime.now())) {
      showCareMessage(context, 'Pick a time in the future.');
      return false;
    }
    try {
      await ref.read(careOpsServiceProvider).createCheckIn(
            patientId: patient.id,
            coachId: coachId,
            scheduledAt: when,
            notes: blankToNull(_notes.text),
          );
      return true;
    } catch (e) {
      if (mounted) showCareError(context, e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(careIsAdminProvider);
    final providers = isAdmin ? ref.watch(careProviderOptionsProvider) : null;
    return CareSheetFrame(
      title: 'New check-in',
      children: [
        PickerField(
          icon: Icons.person_outline,
          label: 'Patient',
          value: _patient?.displayName,
          onTap: () async {
            final picked = await showPatientPicker(context);
            if (picked != null && mounted) setState(() => _patient = picked);
          },
        ),
        const SizedBox(height: 12),
        if (providers != null) ...[
          providers.when(
            data: (all) {
              final coaches = all.where((p) => p.role != AppRole.admin).toList();
              if (coaches.isEmpty) return const Text('No verified coaches are available yet.');
              return DropdownButtonFormField<ProviderOption>(
                initialValue: _coach,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Coach',
                  prefixIcon: Icon(Icons.support_agent_outlined),
                ),
                items: [
                  for (final p in coaches)
                    DropdownMenuItem(value: p, child: Text(p.label, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (p) => setState(() => _coach = p),
              );
            },
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Row(
              children: [
                Expanded(child: Text('Could not load coaches. ${careOpsErrorMessage(e)}')),
                TextButton(
                  onPressed: () => ref.invalidate(careProviderOptionsProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        PickerField(
          icon: Icons.schedule,
          label: 'Date and time',
          value: _when == null ? null : _whenFormat.format(_when!),
          onTap: () async {
            final picked = await pickDateTime(context, initial: _when);
            if (picked != null && mounted) setState(() => _when = picked);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Notes (optional)',
            prefixIcon: Icon(Icons.notes_outlined),
          ),
        ),
        const SizedBox(height: 16),
        AnimatedConfirmButton(
          label: 'Create check-in',
          successLabel: 'Created',
          onPressed: () => _submit(isAdmin),
          onSuccessComplete: () {
            if (mounted) Navigator.of(context).pop(true);
          },
        ),
      ],
    );
  }
}
