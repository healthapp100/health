import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/medicine_adherence_service.dart';
import '../track/add_reminder_sheet.dart';
import '../track/track_providers.dart';

/// Today's doses from the reminder schedules, earliest first. Tap a row to mark it taken (tap
/// again to undo); Skip lives in the row menu. Overdue doses carry a turmeric dot and a word.
class TodaysMedicines extends ConsumerWidget {
  const TodaysMedicines({super.key});

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    DoseItem item,
    Future<void> Function(MedicineAdherenceService s) action, {
    String? offerUndo,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(medicineAdherenceServiceProvider);
    try {
      await action(service);
      ref.invalidate(doseLogsStreamProvider);
      if (offerUndo != null) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(offerUndo),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await service.undo(item.reminder.id, item.scheduledFor);
                  ref.invalidate(doseLogsStreamProvider);
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text(humanizeError(e))));
                }
              },
            ),
          ),
        );
      }
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(humanizeError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final reminders = ref.watch(activeRemindersProvider);
    final logs = ref.watch(doseLogsStreamProvider);
    final now = DateTime.now();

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
            final doses = dosesForDay(list, logs.valueOrNull ?? const [], now);
            if (doses.isEmpty) {
              return Text(
                'No doses are scheduled for today.',
                style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
              );
            }
            return RuledList(
              children: [
                for (var i = 0; i < doses.length; i++)
                  AnimatedListEntry(
                    index: i,
                    child: _DoseRow(
                      item: doses[i],
                      now: now,
                      onToggle: () {
                        final d = doses[i];
                        if (d.answered) {
                          _run(context, ref, d, (s) => s.undo(d.reminder.id, d.scheduledFor));
                        } else {
                          _run(
                            context,
                            ref,
                            d,
                            (s) => s.markTaken(d.reminder.id, d.scheduledFor),
                            offerUndo: '${d.reminder.medicineName} marked as taken.',
                          );
                        }
                      },
                      onSkip: () {
                        final d = doses[i];
                        _run(
                          context,
                          ref,
                          d,
                          (s) => s.markSkipped(d.reminder.id, d.scheduledFor),
                          offerUndo: '${d.reminder.medicineName} marked as skipped.',
                        );
                      },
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

class _DoseRow extends StatelessWidget {
  final DoseItem item;
  final DateTime now;
  final VoidCallback onToggle;
  final VoidCallback onSkip;
  const _DoseRow({
    required this.item,
    required this.now,
    required this.onToggle,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final fmt = DateFormat('h:mm a');
    final overdue = item.isOverdue(now);
    final done = item.answered;
    final name = item.reminder.medicineName;
    final due = fmt.format(item.scheduledFor);

    final String status;
    if (item.taken) {
      status = 'Taken at ${fmt.format(item.log!.recordedAt)}';
    } else if (item.skipped) {
      status = 'Skipped';
    } else if (overdue) {
      status = 'Overdue';
    } else {
      status = 'Due';
    }

    final base = theme.textTheme.titleSmall;
    final titleStyle = done
        ? base?.copyWith(
            color: p.inkMuted,
            decoration: item.taken ? TextDecoration.lineThrough : null,
            decorationColor: p.inkMuted,
          )
        : base;

    final dosage = item.reminder.dosage;
    final toggleLabel = item.taken
        ? 'Undo taken for $name'
        : item.skipped
            ? 'Clear skipped for $name'
            : 'Mark $name as taken';

    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              label: '$name${dosage == null ? '' : ', $dosage'}, due $due, $status',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: titleStyle),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (overdue) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: p.turmeric, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            [due, if (dosage != null) dosage, if (done || overdue) status]
                                .join(', '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: toggleLabel,
            excludeSemantics: true,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onToggle,
              child: Text(done ? 'Undo' : 'Taken'),
            ),
          ),
          if (!done)
            PopupMenuButton<String>(
              tooltip: 'More options for $name',
              icon: Icon(Icons.more_vert, size: 20, color: p.inkMuted),
              onSelected: (v) {
                if (v == 'skip') onSkip();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'skip', child: Text('Skip this dose')),
              ],
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
