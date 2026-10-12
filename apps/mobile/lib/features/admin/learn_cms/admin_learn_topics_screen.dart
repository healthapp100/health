import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/learn_topic.dart';
import '../care_ops/ops_widgets.dart';
import 'admin_learn_subtopics_screen.dart';
import 'learn_cms_providers.dart';
import 'topic_form_sheet.dart';

/// Admin authoring for the Learn module's top level (Topic, Subtopic, Content). Drag to reorder:
/// sort_order is what the patient-facing screen renders by, so this list is the authoring of
/// that order, not a separate preview.
class AdminLearnTopicsScreen extends ConsumerWidget {
  const AdminLearnTopicsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topicsAsync = ref.watch(adminTopicsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Learn topics')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTopicFormSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add topic'),
      ),
      body: ResponsiveContent(
        child: topicsAsync.when(
          data: (topics) {
            if (topics.isEmpty) {
              return const ActionableEmptyState(
                icon: Icons.menu_book_outlined,
                title: 'No topics yet',
                subtitle: 'Add a topic such as Diabetes or Blood pressure. Patients see the list in this order.',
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
                    itemCount: topics.length,
                    onReorderItem: (oldIndex, newIndex) =>
                        _onReorder(context, ref, topics, oldIndex, newIndex),
                    itemBuilder: (context, index) {
                      final topic = topics[index];
                      return KeyedSubtree(
                        key: ValueKey(topic.id),
                        child: CmsRow(
                          leading: DragHandle(index: index),
                          title: topic.title,
                          subtitle: topic.summary ?? topic.slug,
                          statusLabel: topic.published ? 'Published' : 'Draft',
                          statusTone: topic.published ? StatusTone.success : StatusTone.neutral,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                tooltip: 'Edit topic',
                                onPressed: () => showTopicFormSheet(context, ref, topic: topic),
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: Palette.of(context).inkMuted,
                                ),
                                tooltip: 'Delete topic',
                                onPressed: () => _confirmDelete(context, ref, topic),
                              ),
                            ],
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AdminLearnSubtopicsScreen(topic: topic),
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
    List<LearnTopic> topics,
    int oldIndex,
    int newIndex,
  ) async {
    final reordered = List<LearnTopic>.from(topics);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    try {
      await ref.read(learnContentServiceProvider).reorderTopics(reordered.map((t) => t.id).toList());
    } catch (e) {
      if (context.mounted) showOpsSnack(context, 'Could not save the new order. ${humanizeError(e)}');
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, LearnTopic topic) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete this topic?',
      message: '"${topic.title}" and all of its subtopics will be deleted for good.',
    );
    if (!confirmed) return;
    try {
      await ref.read(learnContentServiceProvider).deleteTopic(topic.id);
    } catch (e) {
      if (context.mounted) showOpsSnack(context, 'Could not delete the topic. ${humanizeError(e)}');
    }
  }
}
