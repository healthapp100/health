import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../models/enums.dart';
import 'labs_ops_service.dart';

final labOpsServiceProvider = Provider<LabOpsService>((ref) {
  return LabOpsService(ref.watch(supabaseClientProvider));
});

/// Paginated list state: newest first, 25 per page, optional status filter.
class LabOrdersState {
  final List<LabOpsOrder> orders;
  final LabOrderStatus? filter;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final Object? error;
  final Object? moreError;

  const LabOrdersState({
    this.orders = const [],
    this.filter,
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = true,
    this.error,
    this.moreError,
  });

  LabOrdersState copyWith({
    List<LabOpsOrder>? orders,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    Object? error,
    bool clearError = false,
    Object? moreError,
    bool clearMoreError = false,
  }) =>
      LabOrdersState(
        orders: orders ?? this.orders,
        filter: filter,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        hasMore: hasMore ?? this.hasMore,
        error: clearError ? null : (error ?? this.error),
        moreError: clearMoreError ? null : (moreError ?? this.moreError),
      );
}

class LabOrdersNotifier extends AutoDisposeNotifier<LabOrdersState> {
  int _generation = 0;

  @override
  LabOrdersState build() {
    Future.microtask(refresh);
    return const LabOrdersState();
  }

  Future<void> refresh() async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, clearError: true, clearMoreError: true);
    try {
      final page =
          await ref.read(labOpsServiceProvider).fetchOrders(offset: 0, status: state.filter);
      if (gen != _generation) return;
      state = state.copyWith(
        orders: page,
        loading: false,
        hasMore: page.length == labOrdersPageSize,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> setFilter(LabOrderStatus? status) async {
    if (status == state.filter) return;
    state = LabOrdersState(filter: status);
    await refresh();
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    final gen = _generation;
    state = state.copyWith(loadingMore: true, clearMoreError: true);
    try {
      final page = await ref
          .read(labOpsServiceProvider)
          .fetchOrders(offset: state.orders.length, status: state.filter);
      if (gen != _generation) return;
      state = state.copyWith(
        orders: [...state.orders, ...page],
        loadingMore: false,
        hasMore: page.length == labOrdersPageSize,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loadingMore: false, moreError: e);
    }
  }

  /// Replaces one order in place after an edit (dropping it if it no longer matches the filter).
  void replaceOrder(LabOpsOrder updated) {
    final filter = state.filter;
    final list = [
      for (final o in state.orders)
        if (o.order.id == updated.order.id) updated else o,
    ];
    state = state.copyWith(
      orders: filter == null ? list : list.where((o) => o.order.status == filter).toList(),
    );
  }
}

final labOrdersProvider =
    NotifierProvider.autoDispose<LabOrdersNotifier, LabOrdersState>(LabOrdersNotifier.new);
