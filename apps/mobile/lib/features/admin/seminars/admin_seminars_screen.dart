import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/content.dart';
import '../../learn/learn_providers.dart';
import '../care_ops/ops_widgets.dart';
import 'seminar_edit_screen.dart';

class AdminSeminarsScreen extends ConsumerWidget {
  const AdminSeminarsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seminarsAsync = ref.watch(allSeminarsStreamProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Seminars')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SeminarEditScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add seminar'),
      ),
      body: ResponsiveContent(
        child: seminarsAsync.when(
          data: (seminars) {
            if (seminars.isEmpty) {
              return const ActionableEmptyState(
                icon: Icons.event_outlined,
                title: 'No seminars yet',
                subtitle: 'Add a seminar and patients can register for it.',
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: seminars.length,
              itemBuilder: (context, index) {
                final seminar = seminars[index];
                final (label, tone) = switch (seminar.status) {
                  'cancelled' => ('Cancelled', StatusTone.danger),
                  'completed' => ('Completed', StatusTone.neutral),
                  _ => ('Scheduled', StatusTone.success),
                };
                return CmsRow(
                  title: seminar.title,
                  subtitle: '${seminar.speakerName}, '
                      '${DateFormat('d MMM yyyy, h:mm a').format(seminar.scheduledAt)}, '
                      '${seminar.isOnline ? 'online' : 'in person'}',
                  statusLabel: label,
                  statusTone: tone,
                  trailing: IconButton(
                    icon: Icon(Icons.delete_outline, size: 20, color: Palette.of(context).inkMuted),
                    tooltip: 'Delete ${seminar.title}',
                    onPressed: () => _confirmDelete(context, ref, seminar),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => SeminarEditScreen(seminar: seminar)),
                  ),
                );
              },
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(20),
            child: SkeletonList(count: 4),
          ),
          error: (e, _) => ErrorState(message: humanizeError(e)),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Seminar seminar) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete this seminar?',
      message: '"${seminar.title}" and its registrations will be deleted for good.',
    );
    if (!confirmed) return;
    try {
      await ref.read(contentServiceProvider).deleteSeminar(seminar.id);
    } catch (e) {
      if (context.mounted) showOpsSnack(context, 'Could not delete the seminar. ${humanizeError(e)}');
    }
  }
}
