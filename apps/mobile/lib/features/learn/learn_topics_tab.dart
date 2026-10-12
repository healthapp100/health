import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import 'learn_providers.dart';
import 'learn_widgets.dart';

/// Topic browsing — the Learn module's primary structured navigation (Topic → Subtopic →
/// Content, e.g. Diabetes → Definition/Causes/Symptoms/Diet/FAQs), distinct from the free-form
/// Articles tab (informal reading, not a curated outline). Shown as a typographic index.
class LearnTopicsTab extends ConsumerWidget {
  const LearnTopicsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topicsAsync = ref.watch(learnTopicsProvider);

    return topicsAsync.when(
      data: (topics) {
        if (topics.isEmpty) {
          return const EmptyState(
            title: 'No topics published yet',
            subtitle: 'New health topics are added regularly. Check back soon.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: topics.length,
          itemBuilder: (context, index) {
            final topic = topics[index];
            return AnimatedListEntry(
              index: index,
              child: IndexRow(
                leadingNumber: (index + 1).toString().padLeft(2, '0'),
                title: topic.title,
                summary: topic.summary,
                onTap: () => context.push('/learn/topic/${topic.id}'),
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
    );
  }
}

class TopicSubtopicListScreen extends ConsumerWidget {
  final String topicId;
  const TopicSubtopicListScreen({super.key, required this.topicId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtopicsAsync = ref.watch(learnSubtopicsProvider(topicId));
    final topicAsync = ref.watch(learnTopicByIdProvider(topicId));
    final topic = topicAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(),
      body: ResponsiveContent(
        maxWidth: kReadingWidth + 40,
        child: subtopicsAsync.when(
          data: (subtopics) {
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              itemCount: (subtopics.isEmpty ? 1 : subtopics.length) + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return PageHeader(
                    overline: 'Topic',
                    title: topic?.title ?? '',
                    subtitle: topic?.summary,
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                  );
                }
                if (subtopics.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text(
                      'Nothing has been published for this topic yet.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  );
                }
                final subtopic = subtopics[index - 1];
                return AnimatedListEntry(
                  index: index - 1,
                  child: IndexRow(
                    leadingNumber: index.toString().padLeft(2, '0'),
                    title: subtopic.title,
                    onTap: () => context.push('/learn/topic/$topicId/${subtopic.id}'),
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
}
