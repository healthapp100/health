import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/content.dart';

/// Health Knowledge Library, Blogs, Medical News, and Online Seminars — all public read, no
/// auth required for browsing (supabase/migrations/0007's RLS: published rows are open to
/// everyone, including `Guest` per BLUEPRINT.md §5.2's role list).
class ContentService {
  final SupabaseClient _client;
  const ContentService(this._client);

  /// Page-based (not unbounded) — a category with hundreds of articles should never pull them
  /// all into memory at once. Callers page through via [offset]; [pageSize] rows are requested,
  /// so the caller can tell "more exist" from `results.length == pageSize`.
  static const defaultPageSize = 20;

  Future<List<HealthArticle>> getArticles({
    String? category,
    String contentType = 'article',
    int offset = 0,
    int pageSize = defaultPageSize,
  }) async {
    var query = _client.from('health_articles').select().eq('content_type', contentType);
    if (category != null) {
      query = query.eq('category', category);
    }
    final rows = await query
        .order('published_at', ascending: false)
        .range(offset, offset + pageSize - 1);
    return (rows as List<dynamic>)
        .map((r) => HealthArticle.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// Free-text search across title/summary — powers the Learn tab's search-first browsing
  /// (replacing a wall of 22 always-visible category chips with search + a handful of curated
  /// categories, per the world-class-redesign research pass).
  Future<List<HealthArticle>> searchArticles(
    String query, {
    String contentType = 'article',
    int offset = 0,
    int pageSize = defaultPageSize,
  }) async {
    final escaped = query.replaceAll('%', '');
    final rows = await _client
        .from('health_articles')
        .select()
        .eq('content_type', contentType)
        .or('title.ilike.%$escaped%,summary.ilike.%$escaped%')
        .order('published_at', ascending: false)
        .range(offset, offset + pageSize - 1);
    return (rows as List<dynamic>)
        .map((r) => HealthArticle.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<HealthArticle> getArticleBySlug(String slug) async {
    final row = await _client.from('health_articles').select().eq('slug', slug).single();
    return HealthArticle.fromJson(row);
  }

  /// Featured strip shown at the top of the Blogs section — small and un-paginated by design
  /// (an editorial highlight list is meant to stay short; if it ever needs paging, that's a
  /// product-scope change, not just a query-shape one).
  Future<List<HealthArticle>> getFeaturedArticles({String contentType = 'blog'}) async {
    final rows = await _client
        .from('health_articles')
        .select()
        .eq('content_type', contentType)
        .eq('featured', true)
        .order('published_at', ascending: false)
        .limit(10);
    return (rows as List<dynamic>)
        .map((r) => HealthArticle.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  // ---- Admin: authoring (blogs/articles/news share this one table+form) ----

  String get _userId => _client.auth.currentUser!.id;

  Stream<List<HealthArticle>> watchAllArticlesForAdmin({String? contentType}) {
    var query = _client.from('health_articles').stream(primaryKey: ['id']);
    return query
        .order('created_at', ascending: false)
        .map(
          (rows) => rows
              .map(HealthArticle.fromJson)
              .where((a) => contentType == null || a.contentType == contentType)
              .toList(),
        );
  }

  Future<HealthArticle> createArticle(HealthArticle article) async {
    final row = await _client
        .from('health_articles')
        .insert(article.toInsertJson(_userId))
        .select()
        .single();
    return HealthArticle.fromJson(row);
  }

  Future<void> updateArticle(String id, HealthArticle article) async {
    await _client.from('health_articles').update(article.toUpdateJson()).eq('id', id);
  }

  Future<void> deleteArticle(String id) async {
    await _client.from('health_articles').delete().eq('id', id);
  }

  Future<void> setPublished(String id, bool published) async {
    await _client
        .from('health_articles')
        .update({'published_at': published ? DateTime.now().toUtc().toIso8601String() : null})
        .eq('id', id);
  }

  /// Live view of all seminars, newest-scheduled first — the caller splits into upcoming/past
  /// client-side (no per-patient filter needed here since `seminars: public read all` has no
  /// row-level scoping), so a newly-published seminar or an added recording appears without a
  /// manual refresh.
  Stream<List<Seminar>> watchAllSeminars() {
    return _client
        .from('seminars')
        .stream(primaryKey: ['id'])
        .order('scheduled_at', ascending: false)
        .map((rows) => rows.map(Seminar.fromJson).toList());
  }

  /// [registrationLimit] is checked client-side before the insert — not airtight against a
  /// last-second race between two patients registering simultaneously (that would need a
  /// database-level check constraint or trigger), but sufficient at this app's registration
  /// volume, and consistent with how reordering elsewhere in this codebase favors a simple
  /// client-side approach over heavier server-side guarantees.
  Future<void> registerForSeminar(String seminarId, {int? registrationLimit}) async {
    if (registrationLimit != null) {
      final current = await getRegistrationCount(seminarId);
      if (current >= registrationLimit) {
        throw StateError('This seminar is fully booked.');
      }
    }
    final patientId = _client.auth.currentUser!.id;
    await _client.from('seminar_registrations').insert({
      'seminar_id': seminarId,
      'patient_id': patientId,
    });
  }

  /// RLS already scopes a patient's `select` on `seminar_registrations` to just their own rows,
  /// so one subscription returns exactly the set of seminars they've registered for — used to
  /// back every row of the seminars list with a single query instead of one per-seminar
  /// registration-status query (the N+1 pattern the old per-seminar `.family` provider caused).
  Stream<Set<String>> watchOwnRegisteredSeminarIds() {
    return _client
        .from('seminar_registrations')
        .stream(primaryKey: ['id'])
        .map((rows) => rows.map((r) => r['seminar_id'] as String).toSet());
  }

  Future<void> cancelRegistration(String seminarId) async {
    final patientId = _client.auth.currentUser!.id;
    await _client
        .from('seminar_registrations')
        .delete()
        .eq('seminar_id', seminarId)
        .eq('patient_id', patientId);
  }

  /// A plain `.select()` count is unusable here: RLS scopes a patient's own view of
  /// `seminar_registrations` to just their own row, so a patient-side count is always 0 or 1,
  /// never the true total — the `security definer` RPC (0017) bypasses that row filtering for
  /// exactly this one narrow purpose (a count, never the registrant list).
  Future<int> getRegistrationCount(String seminarId) async {
    final result = await _client.rpc(
      'seminar_registration_count',
      params: {'p_seminar_id': seminarId},
    );
    return (result as num).toInt();
  }

  // ---- Admin: seminar authoring ----

  Future<Seminar> createSeminar(Seminar seminar) async {
    final row = await _client
        .from('seminars')
        .insert(seminar.toInsertJson(_userId))
        .select()
        .single();
    return Seminar.fromJson(row);
  }

  Future<void> updateSeminar(String id, Seminar seminar) async {
    await _client.from('seminars').update(seminar.toUpdateJson()).eq('id', id);
  }

  /// Join link/password live in their own table (0018) because `seminars` is publicly readable.
  /// RLS returns a row only to staff or a patient registered for [seminarId].
  Future<SeminarJoinDetails?> getJoinDetails(String seminarId) async {
    final row = await _client
        .from('seminar_join_details')
        .select()
        .eq('seminar_id', seminarId)
        .maybeSingle();
    return row == null ? null : SeminarJoinDetails.fromJson(row);
  }

  /// Staff only (RLS). An empty link+password removes the row so no stale credentials linger.
  Future<void> saveJoinDetails(String seminarId, SeminarJoinDetails details) async {
    if (details.isEmpty) {
      await _client.from('seminar_join_details').delete().eq('seminar_id', seminarId);
      return;
    }
    await _client.from('seminar_join_details').upsert({
      'seminar_id': seminarId,
      'join_url': details.joinUrl,
      'meeting_password': details.meetingPassword,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> deleteSeminar(String id) async {
    await _client.from('seminars').delete().eq('id', id);
  }
}
