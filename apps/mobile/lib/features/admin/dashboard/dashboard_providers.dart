import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_client.dart';
import 'dashboard_service.dart';

final dashboardServiceProvider = Provider<DashboardService>((ref) {
  return DashboardService(ref.watch(supabaseClientProvider));
});

/// One provider for every stat card; per-count failures live inside [DashboardCounts].
final dashboardCountsProvider = FutureProvider.autoDispose<DashboardCounts>((ref) {
  return ref.watch(dashboardServiceProvider).fetchCounts();
});

final recentAuditProvider = FutureProvider.autoDispose<List<AuditEntry>>((ref) {
  return ref.watch(dashboardServiceProvider).fetchAuditPage(offset: 0, limit: 8);
});
