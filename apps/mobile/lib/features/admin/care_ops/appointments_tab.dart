import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/design_system.dart';
import '../../../models/enums.dart';
import '../../messaging/conversation_screen.dart';
import '../shared/patient_picker.dart';
import 'care_ops_logic.dart';
import 'care_ops_models.dart';
import 'care_ops_providers.dart';
import 'care_ops_widgets.dart';
import 'ops_widgets.dart';

final _whenFormat = DateFormat('EEE, d MMM y · h:mm a');

class AppointmentsTab extends ConsumerWidget {
  const AppointmentsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(careIsAdminProvider);
    final value = ref.watch(careAppointmentsProvider);
    final filter = ref.watch(appointmentStatusFilterProvider);
    final notifier = ref.read(careAppointmentsProvider.notifier);
    return Scaffold(
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _openSchedule(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Schedule visit'),
            )
          : null,
      body: Column(
        children: [
          StatusFilterBar(
            selected: filter,
            onChanged: (s) => ref.read(appointmentStatusFilterProvider.notifier).state = s,
          ),
          Expanded(
            child: PagedListBody<AppointmentRow>(
              value: value,
              onRefresh: notifier.refresh,
              onLoadMore: notifier.loadMore,
              emptyIcon: Icons.event_busy_outlined,
              emptyTitle: filter == null ? 'No visits yet' : 'No visits with this status',
              emptySubtitle: filter == null
                  ? 'Scheduled and requested visits appear here.'
                  : 'Choose All to see every visit.',
              itemBuilder: (context, row, index) => _AppointmentCard(row: row),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSchedule(BuildContext context, WidgetRef ref) async {
    final created = await showOpsSheet<bool>(context, (_) => const _ScheduleAppointmentSheet());
    if (created == true && context.mounted) await _refresh(context, ref);
  }
}

Future<void> _refresh(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(careAppointmentsProvider.notifier).refresh();
  } catch (e) {
    if (context.mounted) showCareError(context, e);
  }
}

class _AppointmentCard extends ConsumerWidget {
  final AppointmentRow row;
  const _AppointmentCard({required this.row});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = row.appointment;
    final theme = Theme.of(context);
    return LedgerRow(
      semanticLabel:
          '${row.patientLabel}, ${appointmentStatusLabel(a.status)}, ${_whenFormat.format(a.scheduledAt.toLocal())}',
      onTap: () async {
        final changed = await showOpsSheet<bool>(context, (_) => _AppointmentDetailSheet(row: row));
        if (changed == true && context.mounted) await _refresh(context, ref);
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WhenCell(when: a.scheduledAt),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.patientLabel,
                  style: theme.textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'With ${row.providerLabel}, ${a.mode.name}',
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
                if ((a.reason ?? '').isNotEmpty)
                  Text(
                    a.reason!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          StatusDotLabel(
            label: appointmentStatusLabel(a.status),
            tone: appointmentStatusTone(a.status),
          ),
        ],
      ),
    );
  }
}

class _AppointmentDetailSheet extends ConsumerStatefulWidget {
  final AppointmentRow row;
  const _AppointmentDetailSheet({required this.row});

  @override
  ConsumerState<_AppointmentDetailSheet> createState() => _AppointmentDetailSheetState();
}

class _AppointmentDetailSheetState extends ConsumerState<_AppointmentDetailSheet> {
  late final TextEditingController _notes;
  late final TextEditingController _room;
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _notes = TextEditingController(text: widget.row.appointment.notes ?? '');
    _room = TextEditingController(text: widget.row.appointment.callRoomId ?? '');
  }

  @override
  void dispose() {
    _notes.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _changeStatus(AppointmentStatus to) async {
    if (statusNeedsConfirmation(to)) {
      final ok = await confirmCareAction(
        context,
        title: to == AppointmentStatus.cancelled ? 'Cancel appointment?' : 'Mark as no-show?',
        message: to == AppointmentStatus.cancelled
            ? 'The patient will see this appointment as cancelled. This cannot be undone.'
            : 'The patient will be recorded as not having attended. This cannot be undone.',
        confirmLabel: to == AppointmentStatus.cancelled ? 'Cancel appointment' : 'Mark no-show',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(careOpsServiceProvider)
          .updateAppointment(widget.row.appointment.id, {'status': to.wireValue});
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
    if (!(_formKey.currentState?.validate() ?? false)) return false;
    try {
      await ref.read(careOpsServiceProvider).updateAppointment(widget.row.appointment.id, {
        'notes': blankToNull(_notes.text),
        'call_room_id': blankToNull(_room.text),
      });
      return true;
    } catch (e) {
      if (mounted) showCareError(context, e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final a = row.appointment;
    return CareSheetFrame(
      title: row.patientLabel,
      subtitle: _whenFormat.format(a.scheduledAt.toLocal()),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: StatusDotLabel(
            label: appointmentStatusLabel(a.status),
            tone: appointmentStatusTone(a.status),
          ),
        ),
        const SizedBox(height: 16),
        DetailLine(label: 'Provider', value: '${row.providerLabel}, ${a.mode.name}'),
        if ((row.patientPhone ?? '').isNotEmpty)
          DetailLine(label: 'Patient phone', value: row.patientPhone!),
        if ((a.reason ?? '').isNotEmpty) DetailLine(label: 'Reason', value: a.reason!),
        if (a.status != AppointmentStatus.cancelled) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => openConversation(
                context,
                appointmentId: a.id,
                title: 'Messages',
                otherPartyName: row.patientLabel,
              ),
              child: const Text('Messages'),
            ),
          ),
        ],
        const Divider(height: 24),
        const Overline('Next step'),
        const SizedBox(height: 8),
        StatusActions(current: a.status, busy: _busy, onPick: _changeStatus),
        const Divider(height: 32),
        Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _room,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Meeting link',
                  helperText: 'An https link the patient will use to join.',
                ),
                validator: validateMeetingLink,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Provider notes'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AnimatedConfirmButton(
          label: 'Save changes',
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

class _ScheduleAppointmentSheet extends ConsumerStatefulWidget {
  const _ScheduleAppointmentSheet();

  @override
  ConsumerState<_ScheduleAppointmentSheet> createState() => _ScheduleAppointmentSheetState();
}

class _ScheduleAppointmentSheetState extends ConsumerState<_ScheduleAppointmentSheet> {
  final _reason = TextEditingController();
  final _room = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  PatientSummary? _patient;
  ProviderOption? _provider;
  DateTime? _when;
  AppointmentMode _mode = AppointmentMode.video;

  @override
  void dispose() {
    _reason.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<bool> _submit() async {
    final patient = _patient;
    final provider = _provider;
    final when = _when;
    if (patient == null || provider == null || when == null) {
      showCareMessage(context, 'Choose a patient, a provider and a time.');
      return false;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return false;
    if (!when.isAfter(DateTime.now())) {
      showCareMessage(context, 'Pick a time in the future.');
      return false;
    }
    try {
      await ref.read(careOpsServiceProvider).createAppointment(
            patientId: patient.id,
            providerId: provider.id,
            scheduledAt: when,
            mode: _mode,
            reason: blankToNull(_reason.text),
            callRoomId: blankToNull(_room.text),
          );
      return true;
    } catch (e) {
      if (mounted) showCareError(context, e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final providers = ref.watch(careProviderOptionsProvider);
    return CareSheetFrame(
      title: 'Schedule a visit',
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
        providers.when(
          data: (list) => list.isEmpty
              ? const Text('No verified providers are available yet.')
              : DropdownButtonFormField<ProviderOption>(
                  initialValue: _provider,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Provider',
                    prefixIcon: Icon(Icons.medical_services_outlined),
                  ),
                  items: [
                    for (final p in list)
                      DropdownMenuItem(
                        value: p,
                        child: Text(p.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (p) => setState(() => _provider = p),
                ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Row(
            children: [
              Expanded(child: Text('Could not load providers. ${careOpsErrorMessage(e)}')),
              TextButton(
                onPressed: () => ref.invalidate(careProviderOptionsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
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
        SegmentedButton<AppointmentMode>(
          segments: [
            for (final m in AppointmentMode.values)
              ButtonSegment(
                value: m,
                label: Text('${m.name[0].toUpperCase()}${m.name.substring(1)}'),
              ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        const SizedBox(height: 12),
        Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _reason,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _room,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Meeting link (optional)',
                  helperText: 'An https link the patient will use to join.',
                ),
                validator: validateMeetingLink,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AnimatedConfirmButton(
          label: 'Schedule',
          successLabel: 'Scheduled',
          onPressed: _submit,
          onSuccessComplete: () {
            if (mounted) Navigator.of(context).pop(true);
          },
        ),
      ],
    );
  }
}
