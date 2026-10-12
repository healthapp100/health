import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/learn_topic.dart';
import '../care_ops/ops_widgets.dart';
import 'learn_cms_providers.dart';
import 'subtopic_edit_screen.dart';

/// Subtopics under one topic (for example Diabetes: Definition, Causes, Symptoms, Diet, FAQs).
/// Each row is a content page. Tapping one opens the full editor rather than a quick-edit sheet,
/// since the body, images, PDFs, links and video need more room than a sheet gives.
class AdminLearnSubtopicsScreen extends ConsumerWidget {
  final LearnTopic topic;
  const AdminLearnSubtopicsScreen({super.key, required this.topic});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtopicsAsync = ref.watch(adminSubtopicsProvider(topic.id));

    return Scaffold(
      appBar: AppBar(title: Text(topic.title)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SubtopicEditScreen(topicId: topic.id)),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add subtopic'),
      ),
      body: ResponsiveContent(
        child: subtopicsAsync.when(
          data: (subtopics) {
            if (subtopics.isEmpty) {
              return const ActionableEmptyState(
                icon: Icons.article_outlined,
                title: 'No subtopics yet',
                subtitle: 'Add pages such as Definition, Causes, Symptoms, Diet or FAQs.',
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Drag the handle to change the order patients see.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: subtopics.length,
                    onReorderItem: (oldIndex, newIndex) =>
                        _onReorder(context, ref, subtopics, oldIndex, newIndex),
                    itemBuilder: (context, index) {
                      final subtopic = subtopics[index];
                      return KeyedSubtree(
                        key: ValueKey(subtopic.id),
                        child: CmsRow(
                          leading: DragHandle(index: index),
                          title: subtopic.title,
                          subtitle: subtopic.hasContent ? 'Has content' : 'No content yet',
                          statusLabel: subtopic.published ? 'Published' : 'Draft',
                          statusTone: subtopic.published ? StatusTone.success : StatusTone.neutral,
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: Palette.of(context).inkMuted,
                            ),
                            tooltip: 'Delete subtopic',
                            onPressed: () => _confirmDelete(context, ref, subtopic),
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  SubtopicEditScreen(topicId: topic.id, subtopic: subtopic),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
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

  Future<void> _onReorder(
    BuildContext context,
    WidgetRef ref,
    List<LearnSubtopic> subtopics,
    int oldIndex,
    int newIndex,
  ) async {
    final reordered = List<LearnSubtopic>.from(subtopics);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    try {
      await ref
          .read(learnContentServiceProvider)
          .reorderSubtopics(reordered.map((s) => s.id).toList());
    } catch (e) {
      if (context.mounted) showOpsSnack(context, 'Could not save the new order. ${humanizeError(e)}');
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, LearnSubtopic subtopic) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete this subtopic?',
      message: '"${subtopic.title}" will be deleted for good.',
    );
    if (!confirmed) return;
    try {
      await ref.read(learnContentServiceProvider).deleteSubtopic(subtopic.id);
    } catch (e) {
      if (context.mounted) showOpsSnack(context, 'Could not delete the subtopic. ${humanizeError(e)}');
    }
  }
}
