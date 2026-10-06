import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/features/admin/dashboard/admin_dashboard_screen.dart';
import 'package:healthcare_platform/features/admin/dashboard/audit_log_screen.dart';
import 'package:healthcare_platform/features/admin/dashboard/dashboard_service.dart';

void main() {
  test('action labels map known actions and fall back to raw', () {
    expect(auditActionLabel('account.deleted'), 'Account deleted');
    expect(auditActionLabel('foo.bar'), 'foo.bar');
  });

  test('category filter builds prefix or-clause', () {
    expect(auditCategoryOrFilter(AuditCategory.all), isNull);
    expect(
      auditCategoryOrFilter(AuditCategory.roles),
      'action.like.profile.*,action.like.account.*',
    );
  });

  test('actor label falls back to System/deleted user', () {
    final e = AuditEntry.fromJson({
      'id': 'a',
      'actor_id': null,
      'actor': null,
      'action': 'account.deleted',
      'metadata': {},
      'created_at': '2026-01-01T00:00:00Z',
    });
    expect(e.actorLabel, 'System/deleted user');
  });

  test('relative time', () {
    final now = DateTime(2026, 1, 1, 12);
    expect(relativeTime(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
  });

  test('attention items only for non-zero counts', () {
    const counts = DashboardCounts({
      DashboardKeys.providersPending: CountResult.ok(2),
      DashboardKeys.apptRequested: CountResult.ok(0),
      DashboardKeys.labOrdersOpen: CountResult.failed('x'),
    });
    final items = buildAttentionItems(counts);
    expect(items.length, 1);
    expect(items.first.route, '/admin/people');
  });
}
