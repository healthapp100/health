import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/content.dart';
import '../../services/content_service.dart';
import 'learn_providers.dart';
import 'learn_topics_tab.dart';
import 'learn_widgets.dart';
import 'saved_tab.dart';

/// Health Knowledge Library + Blogs + Online Seminars — BLUEPRINT.md §5.1's 20+ topic list.
/// Redesigned search-first: a 22-item always-visible chip scroller forces users to scan
/// off-screen options with no way to search, so search now leads, with a handful of common
/// categories as quick filters and the full topic list one tap away in a browsable sheet —
/// the pattern modern health/learning platforms (and this app's own Care/Labs tabs) converge on.
class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({super.key});

  @override
  ConsumerState<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends ConsumerState<LearnScreen> with SingleTickerProviderStateMixin {
  static const allCategories = [
    'diabetes', 'hypertension', 'ckd', 'cancer', 'heart_disease', 'obesity',
    'thyroid', 'liver', 'respiratory', 'mental_health', 'womens_health',
    'mens_health', 'child_health', 'elderly_care', 'nutrition', 'lifestyle_diseases',
    'fitness', 'preventive_care', 'vaccination', 'sleep', 'stress_management', 'immunity',
  ];
  // The handful most patients look for first — everything else is one tap away via "All topics".
  static const quickCategories = [
    'diabetes', 'hypertension', 'nutrition', 'mental_health', 'fitness', 'heart_disease',
  ];

  String? _selectedCategory;
  String _searchQuery = '';
  final _searchController = TextEditingController();
  Timer? _debounce;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _searchQuery = value.trim());
    });
  }

  Future<void> _openAllTopics() async {
    final picked = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _AllTopicsSheet(
        categories: allCategories,
        selected: _selectedCategory,
      ),
    );
    if (picked != _selectedCategory) {
      setState(() => _selectedCategory = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ResponsiveContent(
          maxWidth: kReadingWidth + 40,
          child: Column(
            children: [
              const PageHeader(
                title: 'Learn',
                subtitle: 'Plain explanations of common conditions, written to be read.',
              ),
              TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tabs: const [
                  Tab(text: 'Topics'),
                  Tab(text: 'Blogs'),
                  Tab(text: 'Articles'),
                  Tab(text: 'Seminars'),
                  Tab(text: 'Recordings'),
                  Tab(text: 'Saved'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    const LearnTopicsTab(),
                    const _BlogsTab(),
                    _buildArticlesTab(),
                    _buildSeminarsTab(),
                    _buildPastSeminarsTab(),
                    const SavedTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArticlesTab() {
    final isSearching = _searchQuery.length >= 2;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (v) {
              setState(() {});
              _onSearchChanged(v);
            },
            decoration: InputDecoration(
              hintText: 'Search articles, symptoms, conditions',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
            ),
          ),
        ),
        if (!isSearching)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _CategoryChip(
                  label: 'All',
                  selected: _selectedCategory == null,
                  onTap: () => setState(() => _selectedCategory = null),
                ),
                ...quickCategories.map(
                  (c) => _CategoryChip(
                    label: categoryLabel(c),
                    selected: _selectedCategory == c,
                    onTap: () => setState(() => _selectedCategory = c),
                  ),
                ),
                TextButton(onPressed: _openAllTopics, child: const Text('More categories')),
              ],
            ),
          ),
        Expanded(
          child: _PaginatedArticlesList(
            key: ValueKey('${_selectedCategory ?? 'all'}|$_searchQuery'),
            category: _selectedCategory,
            searchQuery: isSearching ? _searchQuery : null,
          ),
        ),
      ],
    );
  }

  Widget _buildSeminarsTab() {
    final seminarsAsync = ref.watch(upcomingSeminarsProvider);
    // One shared subscription for every registration, not one query per seminar row.
    final registeredIds = ref.watch(ownRegisteredSeminarIdsProvider).valueOrNull ?? const {};
    return seminarsAsync.when(
      data: (seminars) => AsyncListView<Seminar>(
        data: seminars,
        error: null,
        isLoading: false,
        emptyTitle: 'No upcoming seminars',
        emptySubtitle: 'When a seminar is scheduled, it will be listed here with a way to register.',
        itemBuilder: (context, seminar, index) => AnimatedListEntry(
          index: index,
          child: _SeminarTile(seminar: seminar, isRegistered: registeredIds.contains(seminar.id)),
        ),
      ),
      loading: () => const Padding(
        padding: EdgeInsets.all(20),
        child: SkeletonList(count: 3),
      ),
      error: (e, _) => ErrorState(message: humanizeError(e)),
    );
  }

  Widget _buildPastSeminarsTab() {
    final pastAsync = ref.watch(pastSeminarsProvider);
    return pastAsync.when(
      data: (seminars) => AsyncListView<Seminar>(
        data: seminars,
        error: null,
        isLoading: false,
        emptyTitle: 'No recordings yet',
        emptySubtitle: 'Recordings of past seminars will appear here.',
        itemBuilder: (context, seminar, index) => AnimatedListEntry(
          index: index,
          child: _SeminarRow(
            seminar: seminar,
            meta: [seminar.speakerName, DateFormat('d MMM yyyy').format(seminar.scheduledAt)],
            actions: [
              OutlinedButton(
                onPressed: () async {
                  final uri = Uri.tryParse(seminar.recordingUrl ?? '');
                  final opened =
                      uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not open the recording.')),
                    );
                  }
                },
                child: const Text('Watch recording'),
              ),
            ],
          ),
        ),
      ),
      loading: () => const Padding(
        padding: EdgeInsets.all(20),
        child: SkeletonList(count: 3),
      ),
      error: (e, _) => ErrorState(message: humanizeError(e)),
    );
  }
}

/// Page-based article list — a category or search result set isn't bounded, so this fetches
/// [ContentService.defaultPageSize] rows at a time and appends more only when the user actually
/// scrolls near the bottom, rather than pulling an entire category into memory up front. Keyed by
/// category+query at the call site so Flutter tears down and recreates this State (resetting
/// pagination) whenever either changes, instead of hand-written reset logic.
class _PaginatedArticlesList extends ConsumerStatefulWidget {
  final String? category;
  final String? searchQuery;
  final String contentType;
  final Widget? header;
  const _PaginatedArticlesList({
    super.key,
    this.category,
    this.searchQuery,
    this.contentType = 'article',
    this.header,
  });

  @override
  ConsumerState<_PaginatedArticlesList> createState() => _PaginatedArticlesListState();
}

class _PaginatedArticlesListState extends ConsumerState<_PaginatedArticlesList> {
  final _scrollController = ScrollController();
  final List<HealthArticle> _articles = [];
  bool _isLoadingInitial = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadPage();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _isLoadingMore) return;
    if (_scrollController.position.pixels >
        _scrollController.position.maxScrollExtent - 400) {
      _loadPage();
    }
  }

  Future<void> _loadPage() async {
    setState(() {
      if (_articles.isEmpty) {
        _isLoadingInitial = true;
      } else {
        _isLoadingMore = true;
      }
      _error = null;
    });
    try {
      final service = ref.read(contentServiceProvider);
      final page = widget.searchQuery != null
          ? await service.searchArticles(
              widget.searchQuery!,
              contentType: widget.contentType,
              offset: _articles.length,
            )
          : await service.getArticles(
              category: widget.category,
              contentType: widget.contentType,
              offset: _articles.length,
            );
      if (!mounted) return;
      setState(() {
        _articles.addAll(page);
        _hasMore = page.length == ContentService.defaultPageSize;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _isLoadingInitial = _isLoadingMore = false);
    }
  }

  Widget _withHeader(Widget state) {
    if (widget.header == null) return state;
    return Column(children: [widget.header!, Expanded(child: state)]);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingInitial) {
      return _withHeader(
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: SkeletonList(count: 4),
        ),
      );
    }
    if (_error != null && _articles.isEmpty) {
      return _withHeader(ErrorState(message: humanizeError(_error), onRetry: _loadPage));
    }
    if (_articles.isEmpty) {
      return _withHeader(
        EmptyState(
          title: widget.searchQuery != null
              ? 'No articles match "${widget.searchQuery}"'
              : 'No articles in this category yet',
          subtitle: widget.searchQuery != null ? 'Try a different word or a shorter search.' : null,
        ),
      );
    }
    final headerCount = widget.header == null ? 0 : 1;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: headerCount + _articles.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (headerCount == 1 && index == 0) return widget.header!;
        final i = index - headerCount;
        if (i >= _articles.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final article = _articles[i];
        return AnimatedListEntry(
          index: i,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IndexRow(
              title: article.title,
              summary: article.summary,
              onTap: () => context.push('/learn/article/${article.slug}'),
            ),
          ),
        );
      },
    );
  }
}

/// Blogs & Articles module: a Featured strip (editorial highlights, `featured = true`) above
/// the plain reverse-chronological list — "Daily Blog" is simply whatever's newest by
/// `published_at`, so no separate "daily" query/flag is needed beyond the existing ordering.
class _BlogsTab extends ConsumerWidget {
  const _BlogsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featured = ref.watch(featuredBlogsProvider).valueOrNull ?? const <HealthArticle>[];
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (featured.isNotEmpty) ...[
            const SectionHeader(title: 'Featured'),
            for (final blog in featured)
              IndexRow(
                title: blog.title,
                summary: blog.summary,
                onTap: () => context.push('/learn/article/${blog.slug}'),
              ),
            const SizedBox(height: 20),
          ],
          const SectionHeader(title: 'Latest'),
        ],
      ),
    );
    return _PaginatedArticlesList(contentType: 'blog', header: header);
  }
}

class _AllTopicsSheet extends StatelessWidget {
  final List<String> categories;
  final String? selected;
  const _AllTopicsSheet({required this.categories, required this.selected});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      expand: false,
      builder: (context, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('All categories', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in categories)
                      ChoiceChip(
                        label: Text(categoryLabel(c)),
                        selected: c == selected,
                        onSelected: (_) => Navigator.of(context).pop(c == selected ? null : c),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirmCancelRegistration(BuildContext context, String seminarTitle) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cancel registration?'),
      content: Text('You will lose your place in "$seminarTitle".'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep it')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Cancel registration'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// A seminar as a row of the index: typographic date block, title and details, then actions.
class _SeminarRow extends StatelessWidget {
  final Seminar seminar;
  final List<String> meta;
  final List<Widget> actions;
  const _SeminarRow({required this.seminar, required this.meta, required this.actions});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DateBlock(date: seminar.scheduledAt),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(seminar.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(meta.join('  ·  '), style: theme.textTheme.bodySmall),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SeminarTile extends ConsumerWidget {
  final Seminar seminar;
  final bool isRegistered;
  const _SeminarTile({required this.seminar, required this.isRegistered});

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(contentServiceProvider);
    return _SeminarRow(
      seminar: seminar,
      meta: [
        seminar.speakerName,
        DateFormat('EEE h:mm a').format(seminar.scheduledAt),
        seminar.isOnline ? 'Online' : (seminar.venue ?? 'In person'),
      ],
      actions: [
        if (!isRegistered)
          FilledButton(
            onPressed: () async {
              try {
                await service.registerForSeminar(
                  seminar.id,
                  registrationLimit: seminar.registrationLimit,
                );
                if (context.mounted) _toast(context, 'You are registered.');
              } catch (e) {
                if (context.mounted) _toast(context, 'Could not register. ${humanizeError(e)}');
              }
            },
            child: const Text('Register'),
          )
        else ...[
          if (seminar.isOnline)
            FilledButton(
              onPressed: () => _join(context, service),
              child: const Text('Join seminar'),
            ),
          const StatusChip(label: 'Registered', tone: StatusTone.success),
          TextButton(
            onPressed: () async {
              if (!await _confirmCancelRegistration(context, seminar.title)) return;
              try {
                await service.cancelRegistration(seminar.id);
                if (context.mounted) _toast(context, 'Registration cancelled.');
              } catch (e) {
                if (context.mounted) _toast(context, 'Could not cancel. ${humanizeError(e)}');
              }
            },
            child: const Text('Cancel registration'),
          ),
        ],
      ],
    );
  }

  Future<void> _join(BuildContext context, ContentService service) async {
    try {
      final details = await service.getJoinDetails(seminar.id);
      if (!context.mounted) return;
      final url = details?.joinUrl;
      if (url == null || url.isEmpty) {
        _toast(context, 'The joining link has not been shared yet. Check back closer to the start time.');
        return;
      }
      final password = details?.meetingPassword;
      if (password != null && password.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: password));
        if (context.mounted) _toast(context, 'Meeting password copied: $password');
      }
      final uri = Uri.tryParse(url);
      final opened = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) _toast(context, 'Could not open the joining link.');
    } catch (e) {
      if (context.mounted) _toast(context, 'Could not load joining details. ${humanizeError(e)}');
    }
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: selected ? Palette.of(context).onPine : Palette.of(context).ink,
            ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}
