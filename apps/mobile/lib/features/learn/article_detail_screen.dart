import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/bookmark_service.dart';
import 'bookmark_button.dart';
import 'learn_providers.dart';
import 'learn_widgets.dart';

/// Every article carries the "educational only, not medical advice" disclaimer inline
/// (BLUEPRINT.md §3.6 — cheap, non-negotiable, ASCI/DMR Act compliance) rather than relying on
/// a user having seen it once at signup.
class ArticleDetailScreen extends ConsumerWidget {
  final String slug;
  const ArticleDetailScreen({super.key, required this.slug});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final articleAsync = ref.watch(articleBySlugProvider(slug));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (articleAsync.valueOrNull case final article?)
            BookmarkButton(
              type: article.contentType == 'blog' ? BookmarkType.blog : BookmarkType.article,
              contentId: article.id,
            ),
        ],
      ),
      body: articleAsync.when(
        data: (article) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
          child: ResponsiveContent(
            maxWidth: kReadingWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Overline(
                  [
                    categoryLabel(article.category),
                    if (article.publishedAt != null) DateFormat('d MMM yyyy').format(article.publishedAt!),
                  ].join('  ·  '),
                ),
                const SizedBox(height: 10),
                Semantics(header: true, child: Text(article.title, style: theme.textTheme.displaySmall)),
                if (article.summary != null && article.summary!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    article.summary!,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: Palette.of(context).inkMuted,
                      height: 1.6,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const PulseLine(height: 16),
                const SizedBox(height: 20),
                MarkdownBody(data: article.bodyMarkdown, styleSheet: readingStyleSheet(context)),
                const LearnDisclaimer(),
              ],
            ),
          ),
        ),
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(message: humanizeError(e)),
      ),
    );
  }
}
