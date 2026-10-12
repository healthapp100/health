import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/appointment.dart';
import '../../models/enums.dart';
import '../../models/meal_plan.dart';
import '../../models/vital.dart';
import '../profile/profile_providers.dart';
import '../track/add_reminder_sheet.dart';
import '../track/log_vital_sheet.dart';
import '../track/track_providers.dart';
import 'home_providers.dart';

/// A calm "today" page: the date and a plain greeting, what is next in the care loop, the two
/// readings people check most, today's medicines and a few ways in. On wide windows the schedule
/// (next visit, medicines) sits beside the numbers and shortcuts.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _greeting(String? firstName) {
    final hour = DateTime.now().hour;
    final base = hour < 12
        ? 'Good morning'
        : hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    return firstName == null ? base : '$base, $firstName';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appointments = ref.watch(upcomingAppointmentsProvider);
    final monitoringCalls = ref.watch(upcomingMonitoringCallsProvider);
    final fullName = ref.watch(ownProfileProvider).valueOrNull?.fullName?.trim();
    final firstName =
        (fullName == null || fullName.isEmpty) ? null : fullName.split(RegExp(r'\s+')).first;
    final wide = windowSizeClassOf(context) == WindowSizeClass.expanded;

    final nextUp = _NextUp(appointments: appointments, monitoringCalls: monitoringCalls);
    const medicines = _TodaysMedicines();
    const vitals = _VitalsPair();
    const actions = _QuickActions();
    const gap = SizedBox(height: 32);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          // These are Realtime streams; pulling down re-opens the subscriptions, which helps
          // after the app has been in the background or offline.
          onRefresh: () async {
            ref.invalidate(upcomingAppointmentsProvider);
            ref.invalidate(upcomingMonitoringCallsProvider);
            ref.invalidate(ownVitalsStreamProvider);
            ref.invalidate(ownRemindersStreamProvider);
          },
          child: ResponsiveContent(
            maxWidth: wide ? 1100 : 900,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                PageHeader(
                  overline: DateFormat('EEEE, d MMMM').format(DateTime.now()),
                  title: _greeting(firstName),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [nextUp, gap, medicines],
                              ),
                            ),
                            const SizedBox(width: 40),
                            const Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [vitals, gap, actions],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [nextUp, gap, vitals, gap, medicines, gap, actions],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Color _toneColor(Palette p, StatusTone tone) => switch (tone) {
      StatusTone.success => p.moss,
      StatusTone.warning => p.turmeric,
      StatusTone.danger => p.brick,
      StatusTone.info => p.sky,
      StatusTone.neutral => p.inkMuted,
    };

/// The call link staff attach to a confirmed visit; only https links are ever opened.
Uri? _joinUri(Appointment appointment) {
  final live = appointment.status == AppointmentStatus.confirmed ||
      appointment.status == AppointmentStatus.inProgress;
  final raw = appointment.callRoomId;
  if (!live || raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? uri : null;
}

class _NextUp extends StatelessWidget {
  final AsyncValue<List<Appointment>> appointments;
  final AsyncValue<List<MonitoringCall>> monitoringCalls;
  const _NextUp({required this.appointments, required this.monitoringCalls});

  @override
  Widget build(BuildContext context) {
    if (appointments.isLoading || monitoringCalls.isLoading) {
      return const SkeletonCard(withLeadingCircle: false);
    }
    if (appointments.hasError) return ErrorState(message: humanizeError(appointments.error));
    if (monitoringCalls.hasError) return ErrorState(message: humanizeError(monitoringCalls.error));

    final now = DateTime.now();
    final nextAppointments = (appointments.valueOrNull ?? const [])
        .where((a) => a.scheduledAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final nextCalls = (monitoringCalls.valueOrNull ?? const [])
        .where((c) => c.scheduledAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final appointment = nextAppointments.isNotEmpty ? nextAppointments.first : null;
    final call = nextCalls.isNotEmpty ? nextCalls.first : null;
    final theme = Theme.of(context);
    final p = Palette.of(context);

    if (appointment == null && call == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Next up'),
          Text('Nothing booked', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Your next doctor visit or check-in call will appear here.',
            style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => context.go('/care'), child: const Text('Book a visit')),
        ],
      );
    }

    final showAppointment =
        appointment != null && (call == null || appointment.scheduledAt.isBefore(call.scheduledAt));
    final when = showAppointment ? appointment.scheduledAt : call!.scheduledAt;
    final statusEnum = showAppointment ? appointment.status : call!.status;
    final kind = showAppointment ? 'Doctor visit' : 'Check-in call';
    final reason = showAppointment ? appointment.reason : null;
    final joinUri = showAppointment ? _joinUri(appointment) : null;

    final dateText = DateFormat('EEEE, d MMMM').format(when);
    final timeText = DateFormat('h:mm a').format(when);
    final status = appointmentStatusLabel(statusEnum);

    return AnimatedListEntry(
      index: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Next up'),
          Semantics(
            container: true,
            label: 'Next up: $kind, $dateText at $timeText, '
                '${reason != null ? '$reason, ' : ''}$status',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(kind, style: theme.textTheme.titleSmall?.copyWith(color: p.inkMuted)),
                  const SizedBox(height: 4),
                  Text(dateText, style: theme.textTheme.headlineMedium),
                  Text(timeText, style: theme.textTheme.displaySmall),
                  if (reason != null) ...[
                    const SizedBox(height: 8),
                    Text(reason, style: theme.textTheme.bodyMedium),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _toneColor(p, appointmentStatusTone(statusEnum)),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(status, style: theme.textTheme.labelMedium),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (joinUri != null)
                FilledButton.icon(
                  icon: const Icon(Icons.videocam_outlined, size: 20),
                  label: const Text('Join call'),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final opened = await launchUrl(joinUri, mode: LaunchMode.externalApplication);
                    if (!opened) {
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Could not open the call link.')),
                      );
                    }
                  },
                ),
              OutlinedButton(
                onPressed: () => context.go('/care'),
                child: const Text('Open Care'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VitalsPair extends ConsumerWidget {
  const _VitalsPair();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final glucose = ref.watch(latestVitalsProvider(VitalMetric.bloodGlucose));
    final glucoseTrend = ref.watch(vitalTrendProvider(VitalMetric.bloodGlucose));
    final systolic = ref.watch(latestVitalsProvider(VitalMetric.systolicBp));
    final systolicTrend = ref.watch(vitalTrendProvider(VitalMetric.systolicBp));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: 'Latest readings', onSeeAll: () => context.go('/track')),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: glucose.when(
                data: (v) => MetricSummaryCard(
                  icon: Icons.bloodtype_outlined,
                  label: 'Glucose',
                  value: v?.value.toStringAsFixed(0) ?? '--',
                  unit: v?.unit ?? 'mg/dL',
                  accentColor: p.pine,
                  trend: glucoseTrend.valueOrNull?.map((e) => e.value).toList(),
                  onTap: () => context.go('/track'),
                ),
                loading: () => const SkeletonCard(withLeadingCircle: false),
                error: (e, _) => ErrorState(message: humanizeError(e)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: systolic.when(
                data: (v) => MetricSummaryCard(
                  icon: Icons.monitor_heart_outlined,
                  label: 'Systolic BP',
                  value: v?.value.toStringAsFixed(0) ?? '--',
                  unit: v?.unit ?? 'mmHg',
                  accentColor: p.sky,
                  trend: systolicTrend.valueOrNull?.map((e) => e.value).toList(),
                  onTap: () => context.go('/track'),
                ),
                loading: () => const SkeletonCard(withLeadingCircle: false),
                error: (e, _) => ErrorState(message: humanizeError(e)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Active reminders, earliest first. Reminder data records a time and dose but not whether a
/// dose was taken, so each row shows when it is due rather than a tick box.
class _TodaysMedicines extends ConsumerWidget {
  const _TodaysMedicines();

  String? _firstTime(MedicineReminder r) => r.schedule.isEmpty ? null : r.schedule.first.time;

  String _formatTime(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
    if (h == null || m == null) return hhmm;
    return DateFormat('h:mm a').format(DateTime(2000, 1, 1, h, m));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final reminders = ref.watch(activeRemindersProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Medicines today'),
        reminders.when(
          data: (list) {
            if (list.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No medicine reminders yet. Add one and the app will remind you at the same time each day.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => showAddReminderSheet(context, ref),
                    child: const Text('Add a reminder'),
                  ),
                ],
              );
            }
            final sorted = [...list]
              ..sort((a, b) => (_firstTime(a) ?? '99:99').compareTo(_firstTime(b) ?? '99:99'));
            return RuledList(
              children: [
                for (var i = 0; i < sorted.length; i++)
                  AnimatedListEntry(
                    index: i,
                    child: RuledRow(
                      title: sorted[i].medicineName,
                      subtitle: sorted[i].dosage,
                      trailing: _firstTime(sorted[i]) == null
                          ? null
                          : Text(_formatTime(_firstTime(sorted[i])!), style: theme.textTheme.titleSmall),
                    ),
                  ),
              ],
            );
          },
          loading: () => const SkeletonList(count: 2),
          error: (e, _) => ErrorState(
            message: humanizeError(e),
            onRetry: () => ref.invalidate(ownRemindersStreamProvider),
          ),
        ),
      ],
    );
  }
}

typedef _Action = (IconData, String, VoidCallback);

class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = <_Action>[
      (Icons.add_chart_outlined, 'Add a reading', () => showLogVitalSheet(context, ref)),
      (Icons.medical_services_outlined, 'Book a visit', () => context.go('/care')),
      (Icons.menu_book_outlined, 'Learn', () => context.go('/learn')),
      (Icons.science_outlined, 'Lab tests', () => context.push('/labs')),
      (Icons.apps_outlined, 'Services', () => context.push('/services')),
    ];
    final p = Palette.of(context);
    const columns = 2;
    final rows = <List<_Action?>>[];
    for (var i = 0; i < actions.length; i += columns) {
      rows.add([for (var j = 0; j < columns; j++) i + j < actions.length ? actions[i + j] : null]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Go to'),
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.raised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.hairline),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Column(
              children: [
                for (var r = 0; r < rows.length; r++) ...[
                  if (r > 0) Divider(height: 1, color: p.hairline),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < columns; c++) ...[
                          if (c > 0) VerticalDivider(width: 1, color: p.hairline),
                          Expanded(
                            child: rows[r][c] == null
                                ? const SizedBox.shrink()
                                : _ActionTile(
                                    icon: rows[r][c]!.$1,
                                    label: rows[r][c]!.$2,
                                    onTap: rows[r][c]!.$3,
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionTile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        hoverColor: p.pine.withValues(alpha: 0.06),
        focusColor: p.turmeric.withValues(alpha: 0.18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 18, color: p.pine),
                const SizedBox(width: 10),
                Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
