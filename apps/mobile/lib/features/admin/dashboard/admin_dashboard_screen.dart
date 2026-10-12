import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../profile/profile_providers.dart';
import '../shared/admin_widgets.dart';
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
        '$labs open lab ${labs == 1 ? 'order has' : 'orders have'} no report yet',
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
    final columns = responsiveGridColumns(context, compact: 2, medium: 3, expanded: 4);
    final wide = !isCompact(context) && MediaQuery.sizeOf(context).width >= 1000;

    final name = profile.valueOrNull?.fullName ?? profile.valueOrNull?.email;
    final today = DateFormat('EEEE d MMMM').format(DateTime.now());

    final attention = counts.hasValue ? _AttentionSection(counts: counts.value!) : null;
    const activity = _RecentActivity();

    return ResponsiveContent(
      maxWidth: 1100,
      child: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: PageHeader(
                overline: 'Staff',
                title: 'Overview',
                subtitle: name == null ? today : '$today. Signed in as $name.',
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              sliver: SliverToBoxAdapter(
                child: counts.when(
                  loading: () => _StatGrid(columns: columns, cells: _cells(null, loading: true)),
                  error: (e, _) => SizedBox(
                    height: 220,
                    child: ErrorState(
                      message: humanizeError(e),
                      onRetry: () => ref.invalidate(dashboardCountsProvider),
                    ),
                  ),
                  data: (data) => _StatGrid(columns: columns, cells: _cells(data)),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
              sliver: SliverToBoxAdapter(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: attention ?? const SizedBox.shrink()),
                          const SizedBox(width: 32),
                          const Expanded(child: activity),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (attention != null) ...[attention, const SizedBox(height: 28)],
                          activity,
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _cells(DashboardCounts? c, {bool loading = false}) {
    _Stat stat(String label, String key, {bool highlight = false}) =>
        _Stat(label, c?[key], highlight: highlight);
    return [
      _StatCell(
        title: 'Patients',
        route: '/admin/people',
        loading: loading,
        stats: [
          stat('in total', DashboardKeys.patientsTotal),
          stat('joined in 7 days', DashboardKeys.patientsNew7d),
        ],
      ),
      _StatCell(
        title: 'Providers',
        route: '/admin/people',
        loading: loading,
        stats: [
          stat('verified', DashboardKeys.providersVerified),
          stat('pending verification', DashboardKeys.providersPending, highlight: true),
        ],
      ),
      _StatCell(
        title: 'Appointments',
        route: '/admin/care',
        loading: loading,
        stats: [
          stat('awaiting confirmation', DashboardKeys.apptRequested, highlight: true),
          stat('in the next 7 days', DashboardKeys.apptUpcoming7d),
        ],
      ),
      _StatCell(
        title: 'Check-ins',
        route: '/admin/care',
        loading: loading,
        stats: [stat('scheduled', DashboardKeys.checkInsScheduled)],
      ),
      _StatCell(
        title: 'Lab orders',
        route: '/admin/labs',
        loading: loading,
        stats: [stat('open', DashboardKeys.labOrdersOpen)],
      ),
      _StatCell(
        title: 'Articles and blogs',
        route: '/admin/blogs',
        loading: loading,
        stats: [
          stat('articles published', DashboardKeys.articlesPublished),
          stat('blogs published', DashboardKeys.blogsPublished),
        ],
      ),
      _StatCell(
        title: 'Seminars',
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

/// The count cells as one ruled grid: a single hairline block, cells divided by rules.
class _StatGrid extends StatelessWidget {
  final int columns;
  final List<Widget> cells;
  const _StatGrid({required this.columns, required this.cells});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rows = <Widget>[];
    for (var start = 0; start < cells.length; start += columns) {
      final slice = cells.sublist(start, (start + columns).clamp(0, cells.length));
      final children = <Widget>[];
      for (var i = 0; i < columns; i++) {
        if (i > 0) children.add(VerticalDivider(width: 1, color: p.hairline));
        children.add(Expanded(child: i < slice.length ? slice[i] : const SizedBox.shrink()));
      }
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: p.hairline));
      rows.add(IntrinsicHeight(
          child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.hairline),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(11), child: Column(children: rows)),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String title;
  final String route;
  final bool loading;
  final List<_Stat> stats;

  const _StatCell({
    required this.title,
    required this.route,
    required this.stats,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: 'Open $title',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => context.go(route),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 132),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Overline(title)),
                      Icon(Icons.arrow_forward, size: 14, color: p.hairline),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (loading)
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonLine(width: 56, height: 26),
                        SizedBox(height: 8),
                        SkeletonLine(width: 96, height: 12),
                      ],
                    )
                  else
                    for (final s in stats) _StatLine(stat: s),
                ],
              ),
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
    final p = Palette.of(context);
    final result = stat.result;
    if (result == null || result.hasError) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text('${stat.label}: not available', style: theme.textTheme.bodySmall),
      );
    }
    final value = result.value!;
    final highlighted = stat.highlight && value > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text('$value', style: theme.textTheme.headlineMedium),
          const SizedBox(width: 8),
          if (highlighted) ...[
            const Padding(padding: EdgeInsets.only(right: 6), child: AttentionDot(size: 7)),
          ],
          Expanded(
            child: Text(
              stat.label,
              style: theme.textTheme.bodySmall?.copyWith(color: highlighted ? p.ink : null),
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
    final p = Palette.of(context);
    final items = buildAttentionItems(counts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Needs attention'),
        RuledList(
          children: [
            if (items.isEmpty)
              const RuledRow(
                title: 'Nothing is waiting on you',
                subtitle: 'New requests and submissions will show up here.',
              )
            else
              for (final item in items)
                RuledRow(
                  title: item.message,
                  leading: item.urgent
                      ? const AttentionDot()
                      : Icon(Icons.circle_outlined, size: 8, color: p.inkMuted),
                  onTap: () => context.go(item.route),
                ),
          ],
        ),
      ],
    );
  }
}

class _RecentActivity extends ConsumerWidget {
  const _RecentActivity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentAuditProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: 'Recent activity', onSeeAll: () => context.go('/admin/audit')),
        recent.when(
          loading: () => const SkeletonList(),
          error: (e, _) => SizedBox(
            height: 160,
            child: ErrorState(
              message: humanizeError(e),
              onRetry: () => ref.invalidate(recentAuditProvider),
            ),
          ),
          data: (rows) => rows.isEmpty
              ? const SizedBox(
                  height: 160,
                  child: EmptyState(
                    icon: Icons.history,
                    title: 'No activity yet',
                    subtitle: 'Sensitive staff actions will be recorded here.',
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < rows.length; i++)
                      _TimelineRow(entry: rows[i], first: i == 0, last: i == rows.length - 1),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One compact line of the activity timeline: a rail with a small dot, the action, who did it
/// and how long ago.
class _TimelineRow extends StatelessWidget {
  final AuditEntry entry;
  final bool first;
  final bool last;
  const _TimelineRow({required this.entry, required this.first, required this.last});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: CustomPaint(painter: _RailPainter(p.hairline, p.inkMuted, first, last)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 8, top: 6, bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(auditActionLabel(entry.action), style: theme.textTheme.titleSmall),
                  Text(
                    '${entry.actorLabel}, ${relativeTime(entry.createdAt)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RailPainter extends CustomPainter {
  final Color line;
  final Color dot;
  final bool first;
  final bool last;
  const _RailPainter(this.line, this.dot, this.first, this.last);

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    const dotY = 15.0;
    final linePaint = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(Offset(x, first ? dotY : 0), Offset(x, last ? dotY : size.height), linePaint);
    canvas.drawCircle(Offset(x, dotY), 3, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.line != line || old.dot != dot || old.first != first || old.last != last;
}
