import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/features/messaging/messaging_logic.dart';

ChatMessage msg(
  String key,
  DateTime at, {
  String? serverId,
  MessageDelivery d = MessageDelivery.sent,
}) =>
    ChatMessage(
      key: key,
      serverId: serverId,
      senderId: 'u',
      body: 'b$key',
      createdAt: at,
      delivery: d,
    );

void main() {
  final now = DateTime(2026, 10, 21, 15);

  group('day grouping', () {
    test('labels today, yesterday, same year and other years', () {
      expect(dayLabel(DateTime(2026, 10, 21, 1), now), 'Today');
      expect(dayLabel(DateTime(2026, 10, 20, 23), now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 10, 12), now), '12 Oct');
      expect(dayLabel(DateTime(2025, 10, 12), now), '12 Oct 2025');
    });

    test('adds one divider per day', () {
      final items = groupByDay(
        [
          msg('1', DateTime(2026, 10, 12, 9)),
          msg('2', DateTime(2026, 10, 12, 10)),
          msg('3', DateTime(2026, 10, 21, 8)),
        ],
        now,
      );
      expect(
        items.map((i) => i.dayLabel ?? i.message!.key).toList(),
        ['12 Oct', '1', '2', 'Today', '3'],
      );
    });

    test(
      'empty list gives no items',
      () => expect(groupByDay([], now), isEmpty),
    );
  });

  group('character limit', () {
    test('counter shows near the limit only', () {
      expect(showCounter('a' * 899), isFalse);
      expect(showCounter('a' * 900), isTrue);
      expect(remainingChars('a' * 990), 10);
    });

    test('send rules', () {
      expect(canSend('', sending: false), isFalse);
      expect(canSend('   \n', sending: false), isFalse);
      expect(canSend('hello', sending: true), isFalse);
      expect(canSend('hello', sending: false), isTrue);
      expect(canSend('a' * 1000, sending: false), isTrue);
      expect(canSend('a' * 1001, sending: false), isFalse);
      expect(normalizeBody('  hi \n'), 'hi');
    });
  });

  group('optimistic merge', () {
    final t = DateTime(2026, 10, 21, 10);
    test('pending messages follow stored ones', () {
      final merged = mergeMessages(
        [msg('b', t.add(const Duration(minutes: 2))), msg('a', t)],
        [
          msg(
            'local-0',
            t.add(const Duration(minutes: 5)),
            d: MessageDelivery.sending,
          ),
        ],
      );
      expect(merged.map((m) => m.key).toList(), ['a', 'b', 'local-0']);
    });

    test('a confirmed pending message is dropped once the stream has it', () {
      final pending = [msg('local-0', t, serverId: 's1')];
      expect(mergeMessages([], pending).length, 1);
      final server = [msg('s1', t)];
      expect(mergeMessages(server, pending).map((m) => m.key).toList(), ['s1']);
      expect(prunePending(server, pending), isEmpty);
    });

    test('failed messages are kept', () {
      final pending = [msg('local-0', t, d: MessageDelivery.failed)];
      expect(prunePending([msg('s1', t)], pending).length, 1);
    });
  });

  group('errors', () {
    test('keeps the server rejections and hides raw text', () {
      expect(
        friendlySendError(
          'PostgrestException(message: Messages are closed for this visit., code: 42501)',
        ),
        'Messages are closed for this visit.',
      );
      expect(
        friendlySendError(
          'x You are sending messages too quickly. Wait a moment. y',
        ),
        'You are sending messages too quickly. Wait a moment.',
      );
      expect(
        friendlySendError(Exception('boom')),
        'Could not send the message. Try again in a moment.',
      );
      expect(isClosedError('Messages are closed for this visit.'), isTrue);
    });
  });
}
