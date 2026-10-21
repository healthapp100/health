import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/appointment.dart';
import '../../models/enums.dart';
import '../../models/meal_plan.dart';
import '../../models/profile.dart';
import '../../models/services_models.dart';
import '../services/services_providers.dart';
import '../services/services_widgets.dart';
import '../track/track_providers.dart';
import 'book_appointment_sheet.dart';
import 'care_providers.dart';
import '../messaging/conversation_screen.dart';

/// Visits and check-ins together under one tab, since both are "talk to your care team". The
/// two lists map to two distinct tables and RLS policies on purpose: monitoring check-ins are
/// wellness coaching, structurally separate from a doctor consultation.
class CareScreen extends ConsumerStatefulWidget {
  const CareScreen({super.key});

  @override
  ConsumerState<CareScreen> createState() => _CareScreenState();
}

class _CareScreenState extends ConsumerState<CareScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ResponsiveContent(
          child: Column(
            children: [
              PageHeader(
                overline: 'Care',
                title: 'Your care team',
                subtitle: 'Visits, check-ins and the people behind them.',
                trailing: TextButton(
                  onPressed: () => _tabController.animateTo(1),
                  child: const Text('Book a visit'),
                ),
              ),
              TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: 'Visits'),
                  Tab(text: 'Doctors'),
                  Tab(text: 'Nutritionists'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _VisitsTab(onBook: () => _tabController.animateTo(1)),
                    const _FindProviderTab(role: 'doctor'),
                    const _FindProviderTab(role: 'nutritionist'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Only a visit that hasn't already happened or been cancelled can be cancelled.
bool _isCancellable(AppointmentStatus status) =>
    status == AppointmentStatus.requested || status == AppointmentStatus.confirmed;

bool _isUpcoming(AppointmentStatus status) =>
    status == AppointmentStatus.requested ||
    status == AppointmentStatus.confirmed ||
    status == AppointmentStatus.inProgress;

Future<bool> _confirmCancel(BuildContext context, String what, String when) async {
  final p = Palette.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Cancel this $what?'),
      content: Text(when),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Keep $what')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: p.brick),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('Cancel $what'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// The call link staff attach to a confirmed visit; only https links are ever opened.
Uri? _joinUri(Appointment appointment) {
  final live = appointment.status == AppointmentStatus.confirmed ||
      appointment.status == AppointmentStatus.inProgress;
  final raw = appointment.callRoomId;
  if (!live || raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? uri : null;
}

class _VisitsTab extends ConsumerWidget {
  final VoidCallback onBook;
  const _VisitsTab({required this.onBook});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appointments = ref.watch(ownAppointmentsProvider);
    final monitoringCalls = ref.watch(ownMonitoringCallsStreamProvider);
    final mealPlan = ref.watch(todaysMealPlanProvider);

    // Names come from the verified directory, which is already loaded for the other tabs.
    final names = <String, ProviderDirectoryEntry>{
      for (final d in ref.watch(verifiedDoctorsProvider).valueOrNull ?? const <ProviderDirectoryEntry>[])
        d.profileId: d,
      for (final n in ref.watch(verifiedNutritionistsProvider).valueOrNull ?? const <ProviderDirectoryEntry>[])
        n.profileId: n,
    };

    final visits = appointments.when(
      data: (list) {
        if (list.isEmpty) {
          return ActionableEmptyState(
            title: 'No visits yet',
            subtitle: 'Book a visit with a verified doctor and it will show up here.',
            actionLabel: 'Book a visit',
            onAction: onBook,
          );
        }
        final upcoming = list.where((a) => _isUpcoming(a.status)).toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
        final earlier = list.where((a) => !_isUpcoming(a.status)).toList()
          ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (upcoming.isNotEmpty)
              RuledList(
                children: [
                  for (var i = 0; i < upcoming.length; i++)
                    AnimatedListEntry(
                      index: i,
                      child: _VisitRow(
                        appointment: upcoming[i],
                        providerName: names[upcoming[i].providerId]?.fullName,
                      ),
                    ),
                ],
              )
            else
              ActionableEmptyState(
                title: 'No upcoming visits',
                subtitle: 'Book your next visit when you are ready.',
                actionLabel: 'Book a visit',
                onAction: onBook,
              ),
            if (earlier.isNotEmpty) ...[
              const SizedBox(height: 24),
              const SectionHeader(title: 'Earlier'),
              RuledList(
                children: [
                  for (var i = 0; i < earlier.length; i++)
                    AnimatedListEntry(
                      index: i,
                      child: _VisitRow(
                        appointment: earlier[i],
                        providerName: names[earlier[i].providerId]?.fullName,
                        quiet: true,
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
      loading: () => const SkeletonList(count: 2),
      error: (e, _) => ErrorState(
        message: humanizeError(e),
        onRetry: () => ref.invalidate(ownAppointmentsProvider),
      ),
    );

    final checkIns = monitoringCalls.when(
      data: (list) => list.isEmpty
          ? const _QuietNote('No check-ins scheduled. Your care team will set these up if they are needed.')
          : RuledList(
              children: [
                for (var i = 0; i < list.length; i++)
                  AnimatedListEntry(index: i, child: _CheckInRow(call: list[i])),
              ],
            ),
      loading: () => const SkeletonList(count: 1),
      error: (e, _) => ErrorState(
        message: humanizeError(e),
        onRetry: () => ref.invalidate(ownMonitoringCallsStreamProvider),
      ),
    );

    final meals = mealPlan.when(
      data: (plan) => plan == null
          ? const _QuietNote('No meal plan for today. Your nutritionist adds plans here.')
          : _MealPlanBlock(plan: plan),
      loading: () => const SkeletonList(count: 1),
      error: (e, _) => _QuietNote(humanizeError(e)),
    );

    final wide = !isCompact(context);
    final sidebar = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Check-ins'),
        checkIns,
        const SizedBox(height: 24),
        const SectionHeader(title: 'Meal plan for today'),
        meals,
      ],
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [const SectionHeader(title: 'Visits'), visits],
                ),
              ),
              const SizedBox(width: 32),
              Expanded(flex: 5, child: sidebar),
            ],
          )
        else ...[
          const SectionHeader(title: 'Visits'),
          visits,
          const SizedBox(height: 28),
          sidebar,
        ],
      ],
    );
  }
}

class _QuietNote extends StatelessWidget {
  final String text;
  const _QuietNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Palette.of(context).inkMuted),
      ),
    );
  }
}

class _MealPlanBlock extends StatelessWidget {
  final MealPlan plan;
  const _MealPlanBlock({required this.plan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meals = [
      ('Breakfast', plan.breakfast),
      ('Lunch', plan.lunch),
      ('Dinner', plan.dinner),
    ].where((m) => m.$2 != null && m.$2!.trim().isNotEmpty).toList();
    if (meals.isEmpty && (plan.notes == null || plan.notes!.trim().isEmpty)) {
      return const _QuietNote('Today\'s plan has no meals listed yet.');
    }
    return RuledList(
      children: [
        for (final m in meals)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Overline(m.$1),
                const SizedBox(height: 4),
                Text(m.$2!, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        if (plan.notes != null && plan.notes!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Overline('Notes'),
                const SizedBox(height: 4),
                Text(plan.notes!, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
      ],
    );
  }
}

/// One visit: the date and time lead in the serif, then who and why, then status and actions.
class _VisitRow extends ConsumerWidget {
  final Appointment appointment;
  final String? providerName;
  final bool quiet;
  const _VisitRow({required this.appointment, this.providerName, this.quiet = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final when = appointment.scheduledAt;
    final whenLabel = DateFormat('EEE d MMM, h:mm a').format(when);
    final join = _joinUri(appointment);
    final cancellable = _isCancellable(appointment.status);
    final modeLabel = appointment.mode == AppointmentMode.video ? 'Video visit' : 'Audio visit';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat('EEE d MMM').format(when),
                      style: (quiet ? theme.textTheme.titleLarge : theme.textTheme.headlineSmall)
                          ?.copyWith(color: quiet ? p.inkMuted : p.ink),
                    ),
                    Text(
                      DateFormat('h:mm a').format(when).toLowerCase(),
                      style: theme.textTheme.titleLarge?.copyWith(color: p.inkMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              StatusDot(
                label: appointmentStatusLabel(appointment.status),
                tone: appointmentStatusTone(appointment.status),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            providerName ?? 'Your care team',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            [modeLabel, if (appointment.reason != null && appointment.reason!.trim().isNotEmpty) appointment.reason!]
                .join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
          ),
          if (join != null || cancellable || appointment.status != AppointmentStatus.cancelled) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (appointment.status != AppointmentStatus.cancelled)
                  OutlinedButton(
                    onPressed: () => openConversation(
                      context,
                      appointmentId: appointment.id,
                      title: 'Messages',
                      otherPartyName: providerName ?? 'Your care team',
                    ),
                    child: const Text('Messages'),
                  ),
                if (join != null)
                  FilledButton.icon(
                    icon: const Icon(Icons.videocam_outlined, size: 18),
                    label: const Text('Join call'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      var opened = false;
                      try {
                        opened = await launchUrl(join, mode: LaunchMode.externalApplication);
                      } catch (_) {
                        opened = false;
                      }
                      if (!opened) {
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Could not open the call link. Try again in a moment.')),
                        );
                      }
                    },
                  ),
                if (cancellable)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: p.brick),
                    onPressed: () async {
                      if (!await _confirmCancel(context, 'visit', whenLabel)) return;
                      try {
                        await ref.read(appointmentServiceProvider).cancelAppointment(appointment.id);
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Could not cancel the visit. ${humanizeError(e)}')),
                        );
                      }
                    },
                    child: const Text('Cancel visit'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CheckInRow extends ConsumerWidget {
  final MonitoringCall call;
  const _CheckInRow({required this.call});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final whenLabel = DateFormat('EEE d MMM, h:mm a').format(call.scheduledAt);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(whenLabel, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                StatusDot(
                  label: appointmentStatusLabel(call.status),
                  tone: appointmentStatusTone(call.status),
                ),
              ],
            ),
          ),
          if (_isCancellable(call.status))
            TextButton(
              style: TextButton.styleFrom(foregroundColor: p.brick),
              onPressed: () async {
                if (!await _confirmCancel(context, 'check-in', whenLabel)) return;
                try {
                  await ref.read(appointmentServiceProvider).cancelMonitoringCall(call.id);
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not cancel the check-in. ${humanizeError(e)}')),
                  );
                }
              },
              child: const Text('Cancel'),
            ),
        ],
      ),
    );
  }
}

class _FindProviderTab extends ConsumerWidget {
  final String role;
  const _FindProviderTab({required this.role});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDoctor = role == 'doctor';
    final providersAsync =
        isDoctor ? ref.watch(verifiedDoctorsProvider) : ref.watch(verifiedNutritionistsProvider);
    // One shared subscription for every provider's contact info, not one query per row, which
    // avoids an N+1 query pattern as the verified-provider list grows.
    final contactInfoByProvider = ref.watch(allDoctorContactInfoProvider).valueOrNull ?? const {};
    final theme = Theme.of(context);
    final p = Palette.of(context);

    return providersAsync.when(
      data: (providers) {
        if (providers.isEmpty) {
          return ActionableEmptyState(
            title: isDoctor ? 'No verified doctors yet' : 'No verified nutritionists yet',
            subtitle: 'Every provider here is checked before being listed. New ones are added regularly.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'All ${isDoctor ? 'doctors' : 'nutritionists'} are verified. Choose one to see times.',
                style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
              ),
            ),
            RuledList(
              children: [
                for (var i = 0; i < providers.length; i++)
                  AnimatedListEntry(
                    index: i,
                    child: _ProviderRow(
                      provider: providers[i],
                      contactInfo: contactInfoByProvider[providers[i].profileId],
                      onBook: () => showBookAppointmentSheet(context, ref, providers[i]),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
      loading: () => const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 4)),
      error: (e, _) => ErrorState(
        message: humanizeError(e),
        onRetry: () => ref.invalidate(isDoctor ? verifiedDoctorsProvider : verifiedNutritionistsProvider),
      ),
    );
  }
}

class _ProviderRow extends StatelessWidget {
  final ProviderDirectoryEntry provider;
  final DoctorContactInfo? contactInfo;
  final VoidCallback onBook;
  const _ProviderRow({required this.provider, required this.contactInfo, required this.onBook});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final facts = [
      if (provider.yearsExperience != null) '${provider.yearsExperience} years of experience',
      if (contactInfo?.availability != null) contactInfo!.availability!,
      if (contactInfo?.consultationFee != null) 'Fee ${contactInfo!.consultationFee}',
    ].join(' · ');

    return Semantics(
      button: true,
      label: 'Book a visit with ${provider.fullName}',
      excludeSemantics: true,
      child: InkWell(
        hoverColor: p.pine.withValues(alpha: 0.05),
        onTap: onBook,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(provider.fullName, style: theme.textTheme.titleLarge),
                    if (provider.specialty != null) ...[
                      const SizedBox(height: 2),
                      Text(provider.specialty!, style: theme.textTheme.titleSmall),
                    ],
                    if (facts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(facts, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text('Book a visit', style: theme.textTheme.labelLarge?.copyWith(color: p.pine)),
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward, size: 16, color: p.pine),
            ],
          ),
        ),
      ),
    );
  }
}
