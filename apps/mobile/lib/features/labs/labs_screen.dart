import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/providers/service_providers.dart';
import '../../core/supabase/supabase_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/enums.dart';
import '../../models/lab.dart';
import '../admin/labs_ops/lab_report_files.dart';
import '../services/services_widgets.dart';

String _statusExplanation(LabOrderStatus status) => switch (status) {
      LabOrderStatus.ordered => 'The lab will collect your sample soon.',
      LabOrderStatus.sampleCollected => 'Your sample was collected and is on its way to the lab.',
      LabOrderStatus.inLab => 'Your sample is being tested. Results are not ready yet.',
      LabOrderStatus.reported => 'Your report is ready. Open it from the Reports tab.',
      LabOrderStatus.cancelled => 'This order was cancelled.',
    };

// Realtime streams: a lab-staff status update or new result upload reaches the patient
// without a manual refresh.
final _ownLabOrdersProvider = StreamProvider.autoDispose<List<LabOrder>>((ref) {
  return ref.watch(labServiceProvider).watchOwnOrders();
});

final _ownLabResultsProvider = StreamProvider.autoDispose<List<LabResult>>((ref) {
  return ref.watch(labServiceProvider).watchOwnResults();
});

/// Lab orders and the digital reports vault. Booking itself is staff-managed (RLS in
/// supabase/migrations/0005), so this screen is a read-only view of orders and results.
class LabsScreen extends ConsumerWidget {
  const LabsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(_ownLabOrdersProvider);
    final resultsAsync = ref.watch(_ownLabResultsProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Lab tests')),
        body: ResponsiveContent(
          child: Column(
            children: [
              const PageHeader(
                overline: 'Lab tests',
                title: 'Orders and reports',
                subtitle: 'Follow a test from sample to report.',
              ),
              const TabBar(tabs: [Tab(text: 'Orders'), Tab(text: 'Reports')]),
              Expanded(
                child: TabBarView(
                  children: [
                    _stateOr(
                      ordersAsync,
                      onRetry: () => ref.invalidate(_ownLabOrdersProvider),
                      emptyTitle: 'No lab orders yet',
                      emptySubtitle: 'When your care team orders a test, it will appear here.',
                      builder: (orders) => _OrdersList(orders: orders),
                    ),
                    _stateOr(
                      resultsAsync,
                      onRetry: () => ref.invalidate(_ownLabResultsProvider),
                      emptyTitle: 'No reports yet',
                      emptySubtitle: 'Finished reports are kept here so you can open them any time.',
                      builder: (results) => _ResultsList(results: results),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stateOr<T>(
    AsyncValue<List<T>> async, {
    required VoidCallback onRetry,
    required String emptyTitle,
    required String emptySubtitle,
    required Widget Function(List<T>) builder,
  }) {
    return async.when(
      data: (items) => items.isEmpty
          ? ActionableEmptyState(title: emptyTitle, subtitle: emptySubtitle)
          : builder(items),
      loading: () => const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 3)),
      error: (e, _) => ErrorState(message: humanizeError(e), onRetry: onRetry),
    );
  }
}

class _OrdersList extends StatelessWidget {
  final List<LabOrder> orders;
  const _OrdersList({required this.orders});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        RuledList(
          children: [
            for (var i = 0; i < orders.length; i++)
              AnimatedListEntry(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(orders[i].testName, style: theme.textTheme.titleLarge),
                            const SizedBox(height: 8),
                            StatusDot(
                              label: labOrderStatusLabel(orders[i].status),
                              tone: labOrderStatusTone(orders[i].status),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _statusExplanation(orders[i].status),
                              style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      if (orders[i].scheduledAt != null) ...[
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              DateFormat('d MMM').format(orders[i].scheduledAt!),
                              style: theme.textTheme.titleLarge,
                            ),
                            Text('Collection', style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ResultsList extends ConsumerWidget {
  final List<LabResult> results;
  const _ResultsList({required this.results});

  Future<void> _open(BuildContext context, WidgetRef ref, LabResult result) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await openLabReport(ref.read(supabaseClientProvider), result.resultFileUrl!);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the report. Check your connection and try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        RuledList(
          children: [
            for (var i = 0; i < results.length; i++)
              AnimatedListEntry(
                index: i,
                child: Semantics(
                  button: results[i].resultFileUrl != null,
                  child: InkWell(
                    hoverColor: p.pine.withValues(alpha: 0.05),
                    onTap: results[i].resultFileUrl == null ? null : () => _open(context, ref, results[i]),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Overline(DateFormat('d MMM yyyy').format(results[i].reportedAt)),
                                const SizedBox(height: 6),
                                Text(
                                  results[i].resultSummary ?? 'Lab report',
                                  style: theme.textTheme.titleLarge,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (results[i].resultFileUrl != null) ...[
                            Text('Open report', style: theme.textTheme.labelLarge?.copyWith(color: p.pine)),
                            const SizedBox(width: 4),
                            Icon(Icons.open_in_new, size: 16, color: p.pine),
                          ] else
                            Text('No file attached', style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
