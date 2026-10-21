import 'package:supabase_flutter/supabase_flutter.dart';

/// The three kinds of Learn content a patient can save (public.content_bookmarks, migration 0021).
enum BookmarkType {
  article('article', 'Article'),
  blog('blog', 'Blog'),
  subtopic('subtopic', 'Topic page');

  final String value;
  final String label;
  const BookmarkType(this.value, this.label);

  static BookmarkType? fromValue(String? value) {
    for (final t in values) {
      if (t.value == value) return t;
    }
    return null;
  }
}

/// One row of content_bookmarks.
class BookmarkRecord {
  final BookmarkType type;
  final String contentId;
  final DateTime createdAt;
  const BookmarkRecord({required this.type, required this.contentId, required this.createdAt});
}

/// What a saved item needs in order to be listed and opened. [topicId] is set for subtopics and
/// [slug] for articles and blogs.
class ContentStub {
  final String id;
  final String title;
  final String? slug;
  final String? topicId;
  const ContentStub({required this.id, required this.title, this.slug, this.topicId});
}

/// A bookmark whose content still exists and is published.
class SavedItem {
  final BookmarkType type;
  final String contentId;
  final String title;
  final String? slug;
  final String? topicId;
  final DateTime savedAt;
  const SavedItem({
    required this.type,
    required this.contentId,
    required this.title,
    required this.savedAt,
    this.slug,
    this.topicId,
  });

  String get key => '${type.value}:$contentId';

  /// App route that opens this item, or null if it lacks what the route needs.
  String? get route {
    switch (type) {
      case BookmarkType.article:
      case BookmarkType.blog:
        return slug == null ? null : '/learn/article/$slug';
      case BookmarkType.subtopic:
        return topicId == null ? null : '/learn/topic/$topicId/$contentId';
    }
  }
}

/// Groups bookmark content ids by type, so each type needs exactly one batched query.
Map<BookmarkType, List<String>> groupBookmarkIds(Iterable<BookmarkRecord> bookmarks) {
  final grouped = <BookmarkType, List<String>>{};
  for (final b in bookmarks) {
    final ids = grouped.putIfAbsent(b.type, () => []);
    if (!ids.contains(b.contentId)) ids.add(b.contentId);
  }
  return grouped;
}

/// Joins bookmarks with the content that was found, newest first. Bookmarks whose content was
/// unpublished or deleted (absent from [found]) are skipped.
List<SavedItem> resolveSavedItems(
  Iterable<BookmarkRecord> bookmarks,
  Map<BookmarkType, Map<String, ContentStub>> found,
) {
  final items = <SavedItem>[];
  for (final b in bookmarks) {
    final stub = found[b.type]?[b.contentId];
    if (stub == null) continue;
    items.add(SavedItem(
      type: b.type,
      contentId: b.contentId,
      title: stub.title,
      slug: stub.slug,
      topicId: stub.topicId,
      savedAt: b.createdAt,
    ),);
  }
  items.sort((a, b) => b.savedAt.compareTo(a.savedAt));
  return items;
}

class BookmarkService {
  final SupabaseClient _client;
  const BookmarkService(this._client);

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Not signed in.');
    return user.id;
  }

  Future<bool> isSaved(BookmarkType type, String contentId) async {
    final row = await _client
        .from('content_bookmarks')
        .select('content_id')
        .eq('patient_id', _userId)
        .eq('content_type', type.value)
        .eq('content_id', contentId)
        .maybeSingle();
    return row != null;
  }

  /// Saves an item. Saving twice is harmless. [createdAt] lets an undo restore the original
  /// position in the list.
  Future<void> save(BookmarkType type, String contentId, {DateTime? createdAt}) async {
    await _client.from('content_bookmarks').upsert({
      'patient_id': _userId,
      'content_type': type.value,
      'content_id': contentId,
      if (createdAt != null) 'created_at': createdAt.toUtc().toIso8601String(),
    });
  }

  Future<void> remove(BookmarkType type, String contentId) async {
    await _client
        .from('content_bookmarks')
        .delete()
        .eq('patient_id', _userId)
        .eq('content_type', type.value)
        .eq('content_id', contentId);
  }

  /// All saved items that still exist, newest first. Uses one query for the bookmarks and one per
  /// content type that has bookmarks.
  Future<List<SavedItem>> listSaved() async {
    final rows = await _client
        .from('content_bookmarks')
        .select('content_type, content_id, created_at')
        .eq('patient_id', _userId)
        .order('created_at', ascending: false);
    final bookmarks = <BookmarkRecord>[];
    for (final r in rows) {
      final type = BookmarkType.fromValue(r['content_type'] as String?);
      if (type == null) continue;
      bookmarks.add(BookmarkRecord(
        type: type,
        contentId: r['content_id'] as String,
        createdAt: DateTime.parse(r['created_at'] as String),
      ),);
    }
    final grouped = groupBookmarkIds(bookmarks);
    final found = <BookmarkType, Map<String, ContentStub>>{};
    for (final entry in grouped.entries) {
      found[entry.key] = await _fetchStubs(entry.key, entry.value);
    }
    return resolveSavedItems(bookmarks, found);
  }

  Future<Map<String, ContentStub>> _fetchStubs(BookmarkType type, List<String> ids) async {
    final stubs = <String, ContentStub>{};
    if (type == BookmarkType.subtopic) {
      final rows = await _client
          .from('learn_subtopics')
          .select('id, topic_id, title, published')
          .inFilter('id', ids);
      for (final r in rows) {
        if (r['published'] == false) continue;
        final id = r['id'] as String;
        stubs[id] = ContentStub(id: id, title: r['title'] as String, topicId: r['topic_id'] as String?);
      }
      return stubs;
    }
    // RLS hides articles that are unpublished or scheduled for later, so they simply do not return.
    final rows = await _client
        .from('health_articles')
        .select('id, slug, title')
        .eq('content_type', type.value)
        .inFilter('id', ids);
    for (final r in rows) {
      final id = r['id'] as String;
      stubs[id] = ContentStub(id: id, title: r['title'] as String, slug: r['slug'] as String);
    }
    return stubs;
  }
}
