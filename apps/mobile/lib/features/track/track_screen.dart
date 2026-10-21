import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/vital.dart';
import '../../services/medicine_adherence_service.dart';
import 'add_reminder_sheet.dart';
import 'log_vital_sheet.dart';
import 'track_providers.dart';
import 'vital_detail_screen.dart';

/// Readings, today's meals and medicine reminders on one page. Vitals are a glanceable grid
/// (blood pressure is one card, "128/82", the way it is read); the full history for any one
/// metric is a tap away. On wide windows the readings sit beside meals and reminders.
class TrackScreen extends ConsumerWidget {
  const TrackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = windowSizeClassOf(context) == WindowSizeClass.expanded;
    const vitals = _VitalsSummaryGrid();
    const meals = _MealPlanSection();
    const reminders = _RemindersSection();
    const gap = SizedBox(height: 32);

    return Scaffold(
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: wide ? 1100 : 900,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              PageHeader(
                title: 'Track',
                subtitle: 'Your readings, meals and medicines',
                trailing: FilledButton.icon(
                  onPressed: () => showLogVitalSheet(context, ref),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Add a reading'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: wide
                    ? const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: vitals),
                          SizedBox(width: 40),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [meals, gap, reminders],
                            ),
                          ),
                        ],
                      )
                    : const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [vitals, gap, meals, gap, reminders],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String formatReading(double v) => v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 1);

class _VitalsSummaryGrid extends ConsumerWidget {
  const _VitalsSummaryGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final cards = <Widget>[
      _MetricCard(
        metricType: VitalMetric.bloodGlucose,
        label: 'Blood glucose',
        icon: Icons.bloodtype_outlined,
        color: p.pine,
      ),
      _BloodPressureCard(color: p.sky),
      _MetricCard(
        metricType: VitalMetric.weightKg,
        label: 'Weight',
        icon: Icons.monitor_weight_outlined,
        color: p.moss,
      ),
      _MetricCard(
        metricType: VitalMetric.heartRate,
        label: 'Heart rate',
        icon: Icons.favorite_outline,
        color: p.brick,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Readings'),
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: AnimatedListEntry(index: i, child: cards[i])),
              const SizedBox(width: 12),
              Expanded(child: AnimatedListEntry(index: i + 1, child: cards[i + 1])),
            ],
          ),
        ],
      ],
    );
  }
}

class _MetricCard extends ConsumerWidget {
  final String metricType;
  final String label;
  final IconData icon;
  final Color color;
  const _MetricCard({
    required this.metricType,
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(latestVitalsProvider(metricType));
    final trend = ref.watch(vitalTrendProvider(metricType));

    return latest.when(
      data: (v) => MetricSummaryCard(
        icon: icon,
        label: label,
        value: v == null ? '--' : formatReading(v.value),
        unit: v?.unit ?? '',
        accentColor: color,
        trend: trend.valueOrNull?.map((e) => e.value).toList(),
        onTap: () => openVitalDetail(context, metricType),
      ),
      loading: () => const SkeletonCard(withLeadingCircle: false),
      error: (e, _) => ErrorState(message: humanizeError(e)),
    );
  }
}

/// Systolic and diastolic shown together as one reading (for example "128/82"), matching how
/// blood pressure is actually read, rather than as two unrelated cards.
class _BloodPressureCard extends ConsumerWidget {
  final Color color;
  const _BloodPressureCard({required this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final systolic = ref.watch(latestVitalsProvider(VitalMetric.systolicBp));
    final diastolic = ref.watch(latestVitalsProvider(VitalMetric.diastolicBp));
    final systolicTrend = ref.watch(vitalTrendProvider(VitalMetric.systolicBp));

    if (systolic.isLoading || diastolic.isLoading) {
      return const SkeletonCard(withLeadingCircle: false);
    }
    final s = systolic.valueOrNull;
    final d = diastolic.valueOrNull;
    final value = (s == null && d == null)
        ? '--'
        : '${s?.value.toStringAsFixed(0) ?? '--'}/${d?.value.toStringAsFixed(0) ?? '--'}';

    return MetricSummaryCard(
      icon: Icons.monitor_heart_outlined,
      label: 'Blood pressure',
      value: value,
      unit: 'mmHg',
      accentColor: color,
      trend: systolicTrend.valueOrNull?.map((e) => e.value).toList(),
      onTap: () => openVitalDetail(context, VitalMetric.systolicBp),
    );
  }
}

class _MealPlanSection extends ConsumerWidget {
  const _MealPlanSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final planAsync = ref.watch(todaysMealPlanProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Meals today'),
        planAsync.when(
          data: (plan) {
            final meals = <(String, String)>[
              if (plan?.breakfast != null) ('Breakfast', plan!.breakfast!),
              if (plan?.lunch != null) ('Lunch', plan!.lunch!),
              if (plan?.dinner != null) ('Dinner', plan!.dinner!),
            ];
            if (meals.isEmpty) {
              return Text(
                'No meal plan for today. Your coach adds one after your next check-in.',
                style: theme.textTheme.bodyMedium?.copyWith(color: Palette.of(context).inkMuted),
              );
            }
            return RuledList(
              children: [
                for (var i = 0; i < meals.length; i++)
                  AnimatedListEntry(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Overline(meals[i].$1),
                          const SizedBox(height: 4),
                          Text(meals[i].$2, style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
          loading: () => const SkeletonList(count: 2),
          error: (e, _) => ErrorState(
            message: humanizeError(e),
            onRetry: () => ref.invalidate(ownMealPlansStreamProvider),
          ),
        ),
      ],
    );
  }
}

class _RemindersSection extends ConsumerWidget {
  const _RemindersSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remindersAsync = ref.watch(activeRemindersProvider);
    final logs = ref.watch(doseLogsStreamProvider).valueOrNull ?? const <DoseLog>[];
    final now = DateTime.now();
    final theme = Theme.of(context);
    final p = Palette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Medicine reminders'),
        remindersAsync.when(
          data: (reminders) {
            if (reminders.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No reminders yet. Add a medicine and a daily time, and the app will remind you.',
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
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RuledList(
                  children: [
                    for (var i = 0; i < reminders.length; i++)
                      AnimatedListEntry(
                        index: i,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RuledRow(
                          title: reminders[i].medicineName,
                          subtitle: [
                            if (reminders[i].dosage != null) reminders[i].dosage!,
                            if (reminders[i].schedule.isNotEmpty) 'Daily at ${reminders[i].schedule.first.time}',
                          ].join(', ').nullIfEmpty,
                          trailing: Switch(
                            value: reminders[i].active,
                            onChanged: (value) async {
                              try {
                                await ref
                                    .read(medicineReminderServiceProvider)
                                    .setActive(reminders[i].id, value);
                                // ownRemindersStreamProvider picks up the change via Realtime.
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Could not update the reminder. Try again.'),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                              child: _AdherenceStrip(
                                adherence: weekAdherence(reminders[i], logs, now),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  adherenceSummary([for (final r in reminders) weekAdherence(r, logs, now)]),
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => showAddReminderSheet(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add a reminder'),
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

/// Seven small squares, oldest first: filled when every dose that day was taken, outlined
/// otherwise. A label carries the meaning for screen readers and for people who cannot rely on fill.
class _AdherenceStrip extends StatelessWidget {
  final WeekAdherence adherence;
  const _AdherenceStrip({required this.adherence});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: 'Last 7 days: ${adherence.label}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < adherence.taken.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: adherence.taken[i] ? p.pine : Colors.transparent,
                border: Border.all(
                  color: adherence.taken[i]
                      ? p.pine
                      : adherence.scheduled[i]
                          ? p.inkMuted
                          : p.hairline,
                ),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(child: Text(adherence.label, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
