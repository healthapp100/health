import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/services/bookmark_service.dart';

void main() {
  BookmarkRecord rec(BookmarkType t, String id, int day) =>
      BookmarkRecord(type: t, contentId: id, createdAt: DateTime.utc(2026, 1, day));

  test('groupBookmarkIds groups by type and drops duplicates', () {
    final g = groupBookmarkIds([
      rec(BookmarkType.article, 'a1', 1),
      rec(BookmarkType.blog, 'b1', 2),
      rec(BookmarkType.article, 'a2', 3),
      rec(BookmarkType.article, 'a1', 4),
    ]);
    expect(g[BookmarkType.article], ['a1', 'a2']);
    expect(g[BookmarkType.blog], ['b1']);
    expect(g.containsKey(BookmarkType.subtopic), isFalse);
  });

  test('resolveSavedItems orders newest first and skips missing content', () {
    final items = resolveSavedItems(
      [
        rec(BookmarkType.article, 'a1', 1),
        rec(BookmarkType.subtopic, 's1', 5),
        rec(BookmarkType.blog, 'gone', 9),
        rec(BookmarkType.article, 'a2', 3),
      ],
      {
        BookmarkType.article: {
          'a1': const ContentStub(id: 'a1', title: 'One', slug: 'one'),
          'a2': const ContentStub(id: 'a2', title: 'Two', slug: 'two'),
        },
        BookmarkType.subtopic: {
          's1': const ContentStub(id: 's1', title: 'Sub', topicId: 't1'),
        },
        BookmarkType.blog: {},
      },
    );
    expect(items.map((i) => i.title), ['Sub', 'Two', 'One']);
  });

  test('routes open the right screen', () {
    final a = SavedItem(
      type: BookmarkType.blog,
      contentId: 'x',
      title: 't',
      slug: 'my-slug',
      savedAt: DateTime(2026),
    );
    final s = SavedItem(
      type: BookmarkType.subtopic,
      contentId: 's',
      title: 't',
      topicId: 'tp',
      savedAt: DateTime(2026),
    );
    expect(a.route, '/learn/article/my-slug');
    expect(s.route, '/learn/topic/tp/s');
  });

  test('fromValue rejects unknown types', () {
    expect(BookmarkType.fromValue('news'), isNull);
    expect(BookmarkType.fromValue('blog'), BookmarkType.blog);
  });
}
