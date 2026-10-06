import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../models/enums.dart';
import '../../profile/profile_providers.dart';
import 'care_ops_logic.dart';
import 'care_ops_models.dart';
import 'care_ops_service.dart';

/// Admin-only actions (scheduling, choosing another coach) key off this. RLS is the real gate.
final careIsAdminProvider = Provider.autoDispose<bool>((ref) {
  final role = ref.watch(ownProfileProvider).valueOrNull?.role;
  return role == AppRole.admin || role == AppRole.superAdmin;
});

final careOpsServiceProvider =
    Provider((ref) => CareOpsService(ref.watch(supabaseClientProvider)));

/// One loaded page-set of a paginated list.
class PagedState<T> {
  final List<T> items;
  final bool hasMore;
  final bool loadingMore;
  const PagedState(this.items, {required this.hasMore, this.loadingMore = false});

  PagedState<T> copyWith({List<T>? items, bool? hasMore, bool? loadingMore}) => PagedState(
        items ?? this.items,
        hasMore: hasMore ?? this.hasMore,
        loadingMore: loadingMore ?? this.loadingMore,
      );
}

/// Shared offset pagination: first page on build, [loadMore] appends, [refresh] reloads page 1.
abstract class PagedNotifier<T> extends AutoDisposeAsyncNotifier<PagedState<T>> {
  Future<List<T>> fetchPage(int offset);

  Future<PagedState<T>> loadFirst() async {
    final items = await fetchPage(0);
    return PagedState(items, hasMore: items.length >= careOpsPageSize);
  }

  /// Reloads from the top. On failure the existing list stays and the error is rethrown so the
  /// caller can show it.
  Future<void> refresh() async {
    final next = await loadFirst();
    state = AsyncData(next);
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final more = await fetchPage(current.items.length);
      state = AsyncData(PagedState(
        [...current.items, ...more],
        hasMore: more.length >= careOpsPageSize,
      ),);
    } catch (_) {
      // Keep what is on screen and stop auto-loading (otherwise a persistent error would retry
      // on every rebuild); pull-to-refresh starts over.
      state = AsyncData(current.copyWith(loadingMore: false, hasMore: false));
    }
  }
}

/// `null` = all statuses.
final appointmentStatusFilterProvider = StateProvider.autoDispose<AppointmentStatus?>((ref) => null);
final checkInStatusFilterProvider = StateProvider.autoDispose<AppointmentStatus?>((ref) => null);

class AppointmentsNotifier extends PagedNotifier<AppointmentRow> {
  AppointmentStatus? _status;

  @override
  Future<PagedState<AppointmentRow>> build() {
    _status = ref.watch(appointmentStatusFilterProvider);
    return loadFirst();
  }

  @override
  Future<List<AppointmentRow>> fetchPage(int offset) =>
      ref.read(careOpsServiceProvider).fetchAppointments(status: _status, offset: offset);
}

class CheckInsNotifier extends PagedNotifier<CheckInRow> {
  AppointmentStatus? _status;

  @override
  Future<PagedState<CheckInRow>> build() {
    _status = ref.watch(checkInStatusFilterProvider);
    return loadFirst();
  }

  @override
  Future<List<CheckInRow>> fetchPage(int offset) =>
      ref.read(careOpsServiceProvider).fetchCheckIns(status: _status, offset: offset);
}

class MealPlansNotifier extends PagedNotifier<MealPlanRow> {
  @override
  Future<PagedState<MealPlanRow>> build() => loadFirst();

  @override
  Future<List<MealPlanRow>> fetchPage(int offset) =>
      ref.read(careOpsServiceProvider).fetchMealPlans(offset: offset);
}

final careAppointmentsProvider =
    AsyncNotifierProvider.autoDispose<AppointmentsNotifier, PagedState<AppointmentRow>>(
  AppointmentsNotifier.new,
);

final careCheckInsProvider =
    AsyncNotifierProvider.autoDispose<CheckInsNotifier, PagedState<CheckInRow>>(
  CheckInsNotifier.new,
);

final careMealPlansProvider =
    AsyncNotifierProvider.autoDispose<MealPlansNotifier, PagedState<MealPlanRow>>(
  MealPlansNotifier.new,
);

/// Verified providers, fetched once per screen visit (one query).
final careProviderOptionsProvider = FutureProvider.autoDispose<List<ProviderOption>>(
  (ref) => ref.watch(careOpsServiceProvider).fetchProviders(),
);
