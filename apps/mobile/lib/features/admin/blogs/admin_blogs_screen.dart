import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/content.dart';
import '../care_ops/ops_widgets.dart';
import 'admin_blogs_providers.dart';
import 'blog_edit_screen.dart';

/// Admin authoring for blogs, articles and medical news. All three share one table and one form,
/// distinguished by the content type tab (mirrors how health_articles itself models them).
class AdminBlogsScreen extends ConsumerStatefulWidget {
  const AdminBlogsScreen({super.key});

  @override
  ConsumerState<AdminBlogsScreen> createState() => _AdminBlogsScreenState();
}

class _AdminBlogsScreenState extends ConsumerState<AdminBlogsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  static const _types = ['blog', 'article', 'news'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _types.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blogs and articles'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [Tab(text: 'Blogs'), Tab(text: 'Articles'), Tab(text: 'News')],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlogEditScreen(contentType: _types[_tabController.index]),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Write new'),
      ),
      body: ResponsiveContent(
        child: TabBarView(
          controller: _tabController,
          children: _types.map((t) => _BlogList(contentType: t)).toList(),
        ),
      ),
    );
  }
}

class _BlogList extends ConsumerWidget {
  final String contentType;
  const _BlogList({required this.contentType});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final articlesAsync = ref.watch(adminArticlesProvider(contentType));

    return articlesAsync.when(
      data: (articles) {
        if (articles.isEmpty) {
          return const ActionableEmptyState(
            icon: Icons.article_outlined,
            title: 'Nothing here yet',
            subtitle: 'Use Write new to add the first one.',
          );
        }
        final now = DateTime.now();
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: articles.length,
          itemBuilder: (context, index) {
            final article = articles[index];
            final isPublished = article.publishedAt != null && article.publishedAt!.isBefore(now);
            final isScheduled = article.publishedAt != null && article.publishedAt!.isAfter(now);
            final detail = [
              article.category,
              if (isScheduled)
                'Goes live ${DateFormat('d MMM, h:mm a').format(article.publishedAt!)}'
              else if (isPublished)
                DateFormat('d MMM yyyy').format(article.publishedAt!),
              if (article.featured) 'Featured',
            ].join(', ');
            return CmsRow(
              title: article.title,
              subtitle: detail,
              statusLabel: isPublished ? 'Published' : (isScheduled ? 'Scheduled' : 'Draft'),
              statusTone: isPublished
                  ? StatusTone.success
                  : (isScheduled ? StatusTone.info : StatusTone.neutral),
              trailing: IconButton(
                icon: Icon(Icons.delete_outline, size: 20, color: Palette.of(context).inkMuted),
                tooltip: 'Delete ${article.title}',
                onPressed: () => _confirmDelete(context, ref, article),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BlogEditScreen(contentType: contentType, article: article),
                ),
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

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, HealthArticle article) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete this post?',
      message: '"${article.title}" will be deleted for good.',
    );
    if (!confirmed) return;
    try {
      await ref.read(contentServiceProvider).deleteArticle(article.id);
    } catch (e) {
      if (context.mounted) showOpsSnack(context, 'Could not delete the post. ${humanizeError(e)}');
    }
  }
}
