import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/bookmark_service.dart';
import 'bookmark_button.dart';
import 'learn_providers.dart';
import 'learn_widgets.dart';

/// Renders one subtopic's content page — the leaf of Learn's Topic → Subtopic → Content
/// hierarchy. Same "educational only" disclaimer pattern as ArticleDetailScreen.
class SubtopicContentScreen extends ConsumerWidget {
  final String topicId;
  final String subtopicId;
  const SubtopicContentScreen({super.key, required this.topicId, required this.subtopicId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtopicsAsync = ref.watch(learnSubtopicsProvider(topicId));
    final topicTitle = ref.watch(learnTopicByIdProvider(topicId)).valueOrNull?.title;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (subtopicsAsync.valueOrNull?.any((s) => s.id == subtopicId) ?? false)
            BookmarkButton(type: BookmarkType.subtopic, contentId: subtopicId),
        ],
      ),
      body: subtopicsAsync.when(
        data: (subtopics) {
          final matches = subtopics.where((s) => s.id == subtopicId);
          final subtopic = matches.isEmpty ? null : matches.first;
          if (subtopic == null) {
            return const ErrorState(message: 'This content is no longer available.');
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
            child: ResponsiveContent(
              maxWidth: kReadingWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (topicTitle != null && topicTitle.isNotEmpty) ...[
                    Overline(topicTitle),
                    const SizedBox(height: 10),
                  ],
                  Semantics(
                    header: true,
                    child: Text(subtopic.title, style: theme.textTheme.displaySmall),
                  ),
                  const SizedBox(height: 20),
                  const PulseLine(height: 16),
                  const SizedBox(height: 20),
                  if (subtopic.bodyMarkdown != null)
                    MarkdownBody(data: subtopic.bodyMarkdown!, styleSheet: readingStyleSheet(context)),
                  for (final imageUrl in subtopic.imageUrls) ...[
                    const SizedBox(height: 20),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        imageUrl,
                        errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                  if (subtopic.youtubeUrl != null ||
                      subtopic.pdfUrls.isNotEmpty ||
                      subtopic.externalLinks.isNotEmpty) ...[
                    const SizedBox(height: 32),
                    const SectionHeader(title: 'Further reading'),
                    RuledList(
                      children: [
                        if (subtopic.youtubeUrl != null)
                          _LinkRow(label: 'Watch the video', url: subtopic.youtubeUrl!),
                        for (final pdfUrl in subtopic.pdfUrls) _LinkRow(label: 'Read the PDF', url: pdfUrl),
                        for (final link in subtopic.externalLinks) _LinkRow(label: link.label, url: link.url),
                      ],
                    ),
                  ],
                  if (subtopic.referencesText != null) ...[
                    const SizedBox(height: 32),
                    const SectionHeader(title: 'References'),
                    Text(subtopic.referencesText!, style: theme.textTheme.bodySmall),
                  ],
                  const LearnDisclaimer(),
                ],
              ),
            ),
          );
        },
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(message: humanizeError(e)),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  final String label;
  final String url;
  const _LinkRow({required this.label, required this.url});

  @override
  Widget build(BuildContext context) {
    return RuledRow(
      title: label,
      trailing: Icon(Icons.open_in_new, size: 18, color: Palette.of(context).inkMuted),
      onTap: () async {
        final uri = Uri.tryParse(url);
        final opened = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!opened && context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Could not open the link.')));
        }
      },
    );
  }
}
