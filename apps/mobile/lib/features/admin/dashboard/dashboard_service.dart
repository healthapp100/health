import 'package:supabase_flutter/supabase_flutter.dart';

/// Outcome of one count query. A failure is carried as data so a single failing count shows an
/// error on its own card instead of blanking the whole dashboard.
class CountResult {
  final int? value;
  final Object? error;
  const CountResult.ok(int this.value) : error = null;
  const CountResult.failed(Object this.error) : value = null;

  bool get hasError => error != null;
}

/// Counts only — the dashboard never reads patient health rows.
class DashboardCounts {
  final Map<String, CountResult> results;
  const DashboardCounts(this.results);

  CountResult operator [](String key) => results[key] ?? const CountResult.failed('missing');
}

class DashboardKeys {
  static const patientsTotal = 'patientsTotal';
  static const patientsNew7d = 'patientsNew7d';
  static const providersVerified = 'providersVerified';
  static const providersPending = 'providersPending';
  static const apptRequested = 'apptRequested';
  static const apptUpcoming7d = 'apptUpcoming7d';
  static const checkInsScheduled = 'checkInsScheduled';
  static const labOrdersOpen = 'labOrdersOpen';
  static const articlesPublished = 'articlesPublished';
  static const blogsPublished = 'blogsPublished';
  static const seminarsUpcoming = 'seminarsUpcoming';
}

class AuditEntry {
  final String id;
  final String? actorId;
  final String? actorName;
  final String? actorEmail;
  final String action;
  final String? targetTable;
  final String? targetId;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  const AuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.actorId,
    this.actorName,
    this.actorEmail,
    this.targetTable,
    this.targetId,
    this.metadata = const {},
  });

  factory AuditEntry.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final meta = json['metadata'];
    return AuditEntry(
      id: json['id'] as String,
      actorId: json['actor_id'] as String?,
      actorName: actor is Map ? actor['full_name'] as String? : null,
      actorEmail: actor is Map ? actor['email'] as String? : null,
      action: json['action'] as String,
      targetTable: json['target_table'] as String?,
      targetId: json['target_id'] as String?,
      metadata: meta is Map ? Map<String, dynamic>.from(meta) : const {},
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }

  String get actorLabel {
    if (actorName != null && actorName!.trim().isNotEmpty) return actorName!;
    if (actorEmail != null && actorEmail!.isNotEmpty) return actorEmail!;
    return 'System/deleted user';
  }
}

/// Audit categories -> server-side action prefix filters.
enum AuditCategory {
  all('All', []),
  roles('Roles & accounts', ['profile.', 'account.']),
  providers('Providers', ['provider.']),
  labs('Labs', ['lab_result.', 'lab_order.']),
  appointments('Appointments', ['appointment.']);

  final String label;
  final List<String> prefixes;
  const AuditCategory(this.label, this.prefixes);
}

const _auditSelect = '*, actor:profiles!actor_id(full_name,email)';

const _knownActionLabels = <String, String>{
  'profile.role_changed': 'Role changed',
  'provider.verification_changed': 'Provider verification changed',
  'lab_result.created': 'Lab result added',
  'lab_result.updated': 'Lab result updated',
  'lab_result.deleted': 'Lab result deleted',
  'appointment.status_changed': 'Appointment status changed',
  'account.deleted': 'Account deleted',
};

String auditActionLabel(String action) => _knownActionLabels[action] ?? action;

/// Builds a PostgREST `or` filter for the category's action prefixes. Null for "All".
String? auditCategoryOrFilter(AuditCategory category) {
  if (category.prefixes.isEmpty) return null;
  return category.prefixes.map((p) => 'action.like.$p*').join(',');
}

class DashboardService {
  final SupabaseClient _client;
  DashboardService(this._client);

  Future<CountResult> _count(PostgrestFilterBuilder<dynamic> Function() build) async {
    try {
      final n = await build().count(CountOption.exact);
      return CountResult.ok(n.count);
    } catch (e) {
      return CountResult.failed(e);
    }
  }

  PostgrestFilterBuilder<dynamic> _head(String table) => _client.from(table).select('id');

  Future<DashboardCounts> fetchCounts() async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    final in7d = now.add(const Duration(days: 7)).toIso8601String();
    final ago7d = now.subtract(const Duration(days: 7)).toIso8601String();

    final queries = <String, Future<CountResult>>{
      DashboardKeys.patientsTotal: _count(() => _head('profiles').eq('role', 'patient')),
      DashboardKeys.patientsNew7d:
          _count(() => _head('profiles').eq('role', 'patient').gte('created_at', ago7d)),
      DashboardKeys.providersVerified: _count(
        () => _client.from('provider_credentials').select('profile_id').eq('verified', true),
      ),
      DashboardKeys.providersPending: _count(
        () => _client.from('provider_credentials').select('profile_id').eq('verified', false),
      ),
      DashboardKeys.apptRequested: _count(() => _head('appointments').eq('status', 'requested')),
      DashboardKeys.apptUpcoming7d: _count(
        () => _head('appointments')
            .inFilter('status', ['requested', 'confirmed'])
            .gte('scheduled_at', nowIso)
            .lte('scheduled_at', in7d),
      ),
      DashboardKeys.checkInsScheduled: _count(
        () => _head('monitoring_calls')
            .inFilter('status', ['requested', 'confirmed']).gte('scheduled_at', nowIso),
      ),
      DashboardKeys.labOrdersOpen: _count(
        () => _head('lab_orders').not('status', 'in', '(reported,cancelled)'),
      ),
      DashboardKeys.articlesPublished: _count(
        () => _head('health_articles')
            .eq('content_type', 'article')
            .not('published_at', 'is', null)
            .lte('published_at', nowIso),
      ),
      DashboardKeys.blogsPublished: _count(
        () => _head('health_articles')
            .eq('content_type', 'blog')
            .not('published_at', 'is', null)
            .lte('published_at', nowIso),
      ),
      DashboardKeys.seminarsUpcoming: _count(
        () => _head('seminars').eq('status', 'scheduled').gte('scheduled_at', nowIso),
      ),
    };

    final keys = queries.keys.toList();
    final values = await Future.wait(queries.values);
    return DashboardCounts({for (var i = 0; i < keys.length; i++) keys[i]: values[i]});
  }

  Future<List<AuditEntry>> fetchAuditPage({
    required int offset,
    required int limit,
    AuditCategory category = AuditCategory.all,
    DateTime? from,
    DateTime? toInclusive,
  }) async {
    var q = _client.from('audit_log').select(_auditSelect);
    final or = auditCategoryOrFilter(category);
    if (or != null) q = q.or(or);
    if (from != null) {
      q = q.gte('created_at', DateTime(from.year, from.month, from.day).toUtc().toIso8601String());
    }
    if (toInclusive != null) {
      final end = DateTime(toInclusive.year, toInclusive.month, toInclusive.day + 1);
      q = q.lt('created_at', end.toUtc().toIso8601String());
    }
    final rows = await q
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + limit - 1);
    return (rows as List)
        .map((r) => AuditEntry.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }
}
