import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../shared/admin_widgets.dart';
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

/// Read-only audit row. No edit or delete affordance by design: this is an audit trail.
/// Rows with metadata expand in place to show each field as a plain label and value.
class AuditEntryTile extends StatefulWidget {
  final AuditEntry entry;
  final bool expandable;
  const AuditEntryTile({super.key, required this.entry, this.expandable = true});

  @override
  State<AuditEntryTile> createState() => _AuditEntryTileState();
}

class _AuditEntryTileState extends State<AuditEntryTile> {
  bool _open = false;
  bool _hovered = false;

  String _show(Object? v) => v is String ? v : prettyJson(v);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final entry = widget.entry;
    final canOpen = widget.expandable && entry.metadata.isNotEmpty;
    final target = [
      if (entry.targetTable != null) entry.targetTable!,
      if (entry.targetId != null) entry.targetId!,
    ].join(' / ');
    final absolute = DateFormat('d MMM y, h:mm a').format(entry.createdAt);
    final label = auditActionLabel(entry.action);
    final reduce = Motion.reduce(context);

    final head = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text('By ${entry.actorLabel}', style: theme.textTheme.bodySmall),
                if (target.isNotEmpty)
                  Text(
                    target,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: absolute,
            child: Text(relativeTime(entry.createdAt), style: theme.textTheme.bodySmall),
          ),
          if (canOpen) ...[
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: reduce ? Duration.zero : Motion.fast,
              child: Icon(Icons.expand_more, size: 20, color: p.inkMuted),
            ),
          ],
        ],
      ),
    );

    final details = AnimatedSize(
      duration: reduce ? Duration.zero : Motion.base,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      child: !_open
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(absolute, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  for (final e in entry.metadata.entries)
                    DetailRow(e.key, _show(e.value), labelWidth: 130),
                  if (entry.action != label)
                    DetailRow('Action code', entry.action, labelWidth: 130),
                ],
              ),
            ),
    );

    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, details]);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _hovered && canOpen ? p.pine.withValues(alpha: 0.04) : Colors.transparent,
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: canOpen
          ? MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: Semantics(
                button: true,
                expanded: _open,
                label: '$label, by ${entry.actorLabel}',
                child: InkWell(onTap: () => setState(() => _open = !_open), child: body),
              ),
            )
          : body,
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
        maxWidth: 1000,
        child: Column(
          children: [
            const PageHeader(
              overline: 'Staff',
              title: 'Audit log',
              subtitle: 'A read-only record of sensitive actions.',
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            ),
            FilterBar(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              children: [
                for (final c in AuditCategory.values)
                  FilterPill(
                    label: c.label,
                    selected: _category == c,
                    onTap: () => _setCategory(c),
                  ),
                FilterPill(
                  icon: Icons.date_range,
                  label: _range == null
                      ? 'Date range'
                      : '${fmt.format(_range!.start)} to ${fmt.format(_range!.end)}',
                  selected: _range != null,
                  onTap: _pickRange,
                ),
                if (_range != null)
                  IconButton(
                    tooltip: 'Clear date range',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _range = null;
                      _loadFirst();
                    },
                  ),
              ],
            ),
            Divider(height: 1, color: Palette.of(context).hairline),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 5));
    }
    if (_error != null) {
      return ErrorState(message: humanizeError(_error), onRetry: _loadFirst);
    }
    if (_rows.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        title: 'No entries match',
        subtitle: 'Try another category or a wider date range.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadFirst,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        itemCount: _rows.length + 1,
        itemBuilder: (context, i) {
          if (i < _rows.length) return AuditEntryTile(key: ValueKey(_rows[i].id), entry: _rows[i]);
          if (_loadingMore || _moreError != null) {
            return PagingFooter(
              loading: _loadingMore,
              error: _moreError == null ? null : 'Could not load more entries.',
              onRetry: _loadMore,
            );
          }
          if (!_hasMore) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text('End of log', style: Theme.of(context).textTheme.bodySmall),
              ),
            );
          }
          return const SizedBox(height: 48);
        },
      ),
    );
  }
}
