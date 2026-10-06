import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import 'dashboard_providers.dart';
import 'dashboard_service.dart';

String relativeTime(DateTime t, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(t);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return DateFormat('d MMM y').format(t);
}

String prettyJson(Object? value) => const JsonEncoder.withIndent('  ').convert(value);

/// Read-only audit row. No edit/delete affordance by design — this is an audit trail.
class AuditEntryTile extends StatelessWidget {
  final AuditEntry entry;
  final bool expandable;
  const AuditEntryTile({super.key, required this.entry, this.expandable = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final target = [
      if (entry.targetTable != null) entry.targetTable!,
      if (entry.targetId != null) entry.targetId!,
    ].join(' / ');
    final absolute = DateFormat('d MMM y, h:mm a').format(entry.createdAt);
    final subtitle = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('By ${entry.actorLabel}'),
        if (target.isNotEmpty) Text('Target: $target', style: theme.textTheme.bodySmall),
        Text(
          '${relativeTime(entry.createdAt)} - $absolute',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
    final title = Text(auditActionLabel(entry.action));
    const leading = Icon(Icons.history);

    if (!expandable || entry.metadata.isEmpty) {
      return Card(
        child: ListTile(leading: leading, title: title, subtitle: subtitle, isThreeLine: true),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: leading,
        title: title,
        subtitle: subtitle,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Metadata', style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              prettyJson(entry.metadata),
              style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
          ),
          if (entry.action != auditActionLabel(entry.action)) ...[
            const SizedBox(height: 8),
            SelectableText('Action code: ${entry.action}', style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});

  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  static const _pageSize = 30;

  final _scroll = ScrollController();
  final List<AuditEntry> _rows = [];
  AuditCategory _category = AuditCategory.all;
  DateTimeRange? _range;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  Object? _error;
  Object? _moreError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadFirst();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.hasClients && _scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  Future<List<AuditEntry>> _fetch(int offset) {
    return ref.read(dashboardServiceProvider).fetchAuditPage(
          offset: offset,
          limit: _pageSize,
          category: _category,
          from: _range?.start,
          toInclusive: _range?.end,
        );
  }

  Future<void> _loadFirst() async {
    final gen = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _moreError = null;
      _hasMore = true;
    });
    try {
      final page = await _fetch(0);
      if (!mounted || gen != _generation) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(page);
        _hasMore = page.length == _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _error != null) return;
    final gen = _generation;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final page = await _fetch(_rows.length);
      if (!mounted || gen != _generation) return;
      setState(() {
        _rows.addAll(page);
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _moreError = e;
        _loadingMore = false;
      });
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    _range = picked;
    await _loadFirst();
  }

  void _setCategory(AuditCategory c) {
    if (c == _category) return;
    _category = c;
    _loadFirst();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM');
    return Scaffold(
      appBar: AppBar(title: const Text('Audit log')),
      body: ResponsiveContent(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  for (final c in AuditCategory.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.label),
                        selected: _category == c,
                        onSelected: (_) => _setCategory(c),
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: Text(
                      _range == null
                          ? 'Date range'
                          : '${fmt.format(_range!.start)} - ${fmt.format(_range!.end)}',
                    ),
                    onPressed: _pickRange,
                  ),
                  if (_range != null)
                    IconButton(
                      tooltip: 'Clear date range',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _range = null;
                        _loadFirst();
                      },
                    ),
                ],
              ),
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 5));
    }
    if (_error != null) {
      return ErrorState(message: 'Could not load audit log. $_error', onRetry: _loadFirst);
    }
    if (_rows.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        title: 'No audit entries',
        subtitle: 'Nothing matches these filters.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadFirst,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _rows.length + 1,
        itemBuilder: (context, i) {
          if (i < _rows.length) return AuditEntryTile(entry: _rows[i]);
          if (_loadingMore) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (_moreError != null) {
            return Padding(
              padding: const EdgeInsets.all(8),
              child: Center(
                child: TextButton.icon(
                  onPressed: _loadMore,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Could not load more. Retry'),
                ),
              ),
            );
          }
          if (!_hasMore) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: Text('End of log')),
            );
          }
          return const SizedBox(height: 48);
        },
      ),
    );
  }
}
