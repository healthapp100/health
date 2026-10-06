import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../profile/profile_providers.dart';
import 'audit_log_screen.dart';
import 'dashboard_providers.dart';
import 'dashboard_service.dart';

/// One attention item derived from the counts. Pure so it can be unit tested.
class AttentionItem {
  final String message;
  final String route;
  final bool urgent;
  const AttentionItem(this.message, this.route, {this.urgent = false});
}

List<AttentionItem> buildAttentionItems(DashboardCounts counts) {
  int? n(String key) => counts[key].value;
  final items = <AttentionItem>[];
  final pending = n(DashboardKeys.providersPending) ?? 0;
  if (pending > 0) {
    items.add(
      AttentionItem(
        '$pending ${pending == 1 ? 'provider awaits' : 'providers await'} verification',
        '/admin/people',
        urgent: true,
      ),
    );
  }
  final requested = n(DashboardKeys.apptRequested) ?? 0;
  if (requested > 0) {
    items.add(
      AttentionItem(
        '$requested appointment ${requested == 1 ? 'request is' : 'requests are'} waiting '
            'for confirmation',
        '/admin/care',
        urgent: true,
      ),
    );
  }
  final labs = n(DashboardKeys.labOrdersOpen) ?? 0;
  if (labs > 0) {
    items.add(
      AttentionItem(
        '$labs open lab ${labs == 1 ? 'order' : 'orders'} not yet reported',
        '/admin/labs',
      ),
    );
  }
  return items;
}

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(recentAuditProvider);
    ref.invalidate(ownProfileProvider);
    ref.invalidate(dashboardCountsProvider);
    try {
      await ref.read(dashboardCountsProvider.future);
    } catch (_) {
      // Errors surface in the UI state; the refresh indicator just needs to complete.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(ownProfileProvider);
    final counts = ref.watch(dashboardCountsProvider);
    final theme = Theme.of(context);
    final columns = responsiveGridColumns(context, compact: 2, medium: 3, expanded: 4);

    final name = profile.valueOrNull?.fullName ?? profile.valueOrNull?.email;

    return ResponsiveContent(
      maxWidth: 1100,
      child: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null ? 'Welcome' : 'Welcome, $name',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text('Platform overview', style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: counts.when(
                loading: () => _cardGrid(columns, _cards(null, loading: true)),
                error: (e, _) => SliverToBoxAdapter(
                  child: ErrorState(
                    message: 'Could not load dashboard. $e',
                    onRetry: () => ref.invalidate(dashboardCountsProvider),
                  ),
                ),
                data: (data) => _cardGrid(columns, _cards(data)),
              ),
            ),
            if (counts.hasValue)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(child: _AttentionSection(counts: counts.value!)),
              ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
              sliver: SliverToBoxAdapter(child: _RecentActivity()),
            ),
          ],
        ),
      ),
    );
  }

  SliverGrid _cardGrid(int columns, List<Widget> children) {
    return SliverGrid(
      delegate: SliverChildListDelegate(children),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 148,
      ),
    );
  }

  List<Widget> _cards(DashboardCounts? c, {bool loading = false}) {
    CountResult? r(String key) => c?[key];
    _Stat stat(String label, String key, {bool highlight = false}) =>
        _Stat(label, r(key), highlight: highlight);
    return [
      _StatCard(
        title: 'Patients',
        icon: Icons.groups_outlined,
        route: '/admin/people',
        loading: loading,
        stats: [
          stat('total', DashboardKeys.patientsTotal),
          stat('joined in 7 days', DashboardKeys.patientsNew7d),
        ],
      ),
      _StatCard(
        title: 'Providers',
        icon: Icons.medical_services_outlined,
        route: '/admin/people',
        loading: loading,
        stats: [
          stat('verified', DashboardKeys.providersVerified),
          stat('pending verification', DashboardKeys.providersPending, highlight: true),
        ],
      ),
      _StatCard(
        title: 'Appointments',
        icon: Icons.event_available_outlined,
        route: '/admin/care',
        loading: loading,
        stats: [
          stat('awaiting confirmation', DashboardKeys.apptRequested, highlight: true),
          stat('upcoming (7 days)', DashboardKeys.apptUpcoming7d),
        ],
      ),
      _StatCard(
        title: 'Check-ins',
        icon: Icons.phone_in_talk_outlined,
        route: '/admin/care',
        loading: loading,
        stats: [stat('scheduled', DashboardKeys.checkInsScheduled)],
      ),
      _StatCard(
        title: 'Lab orders',
        icon: Icons.science_outlined,
        route: '/admin/labs',
        loading: loading,
        stats: [stat('open', DashboardKeys.labOrdersOpen)],
      ),
      _StatCard(
        title: 'Articles & blogs',
        icon: Icons.article_outlined,
        route: '/admin/blogs',
        loading: loading,
        stats: [
          stat('articles published', DashboardKeys.articlesPublished),
          stat('blogs published', DashboardKeys.blogsPublished),
        ],
      ),
      _StatCard(
        title: 'Seminars',
        icon: Icons.co_present_outlined,
        route: '/admin/seminars',
        loading: loading,
        stats: [stat('upcoming', DashboardKeys.seminarsUpcoming)],
      ),
    ];
  }
}

class _Stat {
  final String label;
  final CountResult? result;
  final bool highlight;
  const _Stat(this.label, this.result, {this.highlight = false});
}

class _StatCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String route;
  final bool loading;
  final List<_Stat> stats;

  const _StatCard({
    required this.title,
    required this.icon,
    required this.route,
    required this.stats,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final attention = stats.any((s) => s.highlight && (s.result?.value ?? 0) > 0);
    return Semantics(
      button: true,
      label: '$title, open section',
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: attention
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: scheme.error, width: 1.5),
              )
            : null,
        child: InkWell(
          onTap: () => context.go(route),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18, color: scheme.outline),
                  ],
                ),
                const SizedBox(height: 10),
                if (loading)
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: 60, height: 22),
                      SizedBox(height: 10),
                      SkeletonLine(width: 100, height: 12),
                    ],
                  )
                else
                  for (final s in stats) _StatLine(stat: s),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  final _Stat stat;
  const _StatLine({required this.stat});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = stat.result;
    if (result == null || result.hasError) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 14, color: theme.colorScheme.error),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${stat.label}: unavailable',
                style: theme.textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    final value = result.value!;
    final highlighted = stat.highlight && value > 0;
    final color = highlighted ? theme.colorScheme.error : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$value',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: color),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              stat.label,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _AttentionSection extends StatelessWidget {
  final DashboardCounts counts;
  const _AttentionSection({required this.counts});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = buildAttentionItems(counts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Needs attention', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (items.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('All caught up'),
              subtitle: Text('Nothing is waiting on you right now.'),
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final item in items)
                  ListTile(
                    leading: Icon(
                      item.urgent ? Icons.priority_high : Icons.info_outline,
                      color: item.urgent ? theme.colorScheme.error : null,
                    ),
                    title: Text(item.message),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go(item.route),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RecentActivity extends ConsumerWidget {
  const _RecentActivity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final recent = ref.watch(recentAuditProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Recent activity', style: theme.textTheme.titleMedium)),
            TextButton(
              onPressed: () => context.go('/admin/audit'),
              child: const Text('View all'),
            ),
          ],
        ),
        recent.when(
          loading: () => const SkeletonList(),
          error: (e, _) => SizedBox(
            height: 160,
            child: ErrorState(
              message: 'Could not load recent activity. $e',
              onRetry: () => ref.invalidate(recentAuditProvider),
            ),
          ),
          data: (rows) => rows.isEmpty
              ? const SizedBox(
                  height: 160,
                  child: EmptyState(
                    icon: Icons.history,
                    title: 'No activity yet',
                    subtitle: 'Sensitive admin actions will be recorded here.',
                  ),
                )
              : Column(
                  children: [for (final r in rows) AuditEntryTile(entry: r, expandable: false)],
                ),
        ),
      ],
    );
  }
}
