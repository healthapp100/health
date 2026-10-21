import 'package:intl/intl.dart';

/// Pure logic for visit messages. No Flutter or Supabase imports so it is cheap to unit test.

/// Matches the database check on public.appointment_messages.body.
const int kMessageLimit = 1000;

/// The counter appears once this many characters are used.
const int kCounterThreshold = 900;

enum MessageDelivery { sent, sending, failed }

class ChatMessage {
  /// Stable key in the list. The server id for stored messages, a local id for pending ones.
  final String key;

  /// Server id once the insert has been confirmed.
  final String? serverId;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final MessageDelivery delivery;

  const ChatMessage({
    required this.key,
    this.serverId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.delivery = MessageDelivery.sent,
  });

  factory ChatMessage.fromRow(Map<String, dynamic> row) {
    final id = row['id'] as String;
    return ChatMessage(
      key: id,
      serverId: id,
      senderId: row['sender_id'] as String,
      body: row['body'] as String,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  ChatMessage copyWith({String? serverId, MessageDelivery? delivery}) => ChatMessage(
        key: key,
        serverId: serverId ?? this.serverId,
        senderId: senderId,
        body: body,
        createdAt: createdAt,
        delivery: delivery ?? this.delivery,
      );
}

/// Combines stored messages with local ones that are sending, failed, or sent but not yet seen on
/// the stream. A local message is dropped once its server id appears in [server]. Local messages
/// follow the stored ones, in the order they were written.
List<ChatMessage> mergeMessages(List<ChatMessage> server, List<ChatMessage> pending) {
  final stored = [...server]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final ids = {for (final m in stored) m.key};
  final local = [
    for (final m in pending)
      if (m.serverId == null || !ids.contains(m.serverId)) m,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return [...stored, ...local];
}

/// Local messages still worth keeping after a fresh server snapshot.
List<ChatMessage> prunePending(List<ChatMessage> server, List<ChatMessage> pending) {
  final ids = {for (final m in server) m.key};
  return [
    for (final m in pending)
      if (m.serverId == null || !ids.contains(m.serverId)) m,
  ];
}

/// A row in the rendered thread: a day divider or a message.
class ThreadItem {
  final String? dayLabel;
  final ChatMessage? message;
  const ThreadItem.day(String label)
      : dayLabel = label,
        message = null;
  const ThreadItem.message(ChatMessage m)
      : message = m,
        dayLabel = null;
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// 'Today', 'Yesterday', '12 Oct', or '12 Oct 2024' for another year.
String dayLabel(DateTime day, DateTime now) {
  final d = day.toLocal();
  if (_sameDay(d, now)) return 'Today';
  if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  return d.year == now.year ? DateFormat('d MMM').format(d) : DateFormat('d MMM y').format(d);
}

/// Inserts a day divider before the first message of each calendar day. Expects oldest first.
List<ThreadItem> groupByDay(List<ChatMessage> messages, DateTime now) {
  final items = <ThreadItem>[];
  DateTime? current;
  for (final m in messages) {
    final d = m.createdAt.toLocal();
    if (current == null || !_sameDay(current, d)) {
      items.add(ThreadItem.day(dayLabel(d, now)));
      current = d;
    }
    items.add(ThreadItem.message(m));
  }
  return items;
}

String timeLabel(DateTime t) => DateFormat('h:mm a').format(t.toLocal()).toLowerCase();

/// Characters left before the limit, counting the text as typed.
int remainingChars(String text) => kMessageLimit - text.length;

bool showCounter(String text) => text.length >= kCounterThreshold;

/// What would be stored: the database trims before checking length.
String normalizeBody(String text) => text.trim();

bool canSend(String text, {required bool sending}) {
  final body = normalizeBody(text);
  return !sending && body.isNotEmpty && body.length <= kMessageLimit;
}

const String kClosedMessage = 'Messages are closed for this visit.';
const String kRateLimitMessage = 'You are sending messages too quickly. Wait a moment.';

/// Plain text for a failed send. The server's own friendly rejections are kept as written.
String friendlySendError(Object? error) {
  final text = '$error';
  if (text.contains(kClosedMessage)) return kClosedMessage;
  if (text.contains(kRateLimitMessage)) return kRateLimitMessage;
  final lower = text.toLowerCase();
  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('timeout')) {
    return 'No connection right now. Check your internet and try again.';
  }
  return 'Could not send the message. Try again in a moment.';
}

bool isClosedError(Object? error) => '$error'.contains(kClosedMessage);
