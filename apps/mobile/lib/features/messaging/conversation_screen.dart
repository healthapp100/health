import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import 'messaging_logic.dart';
import 'messaging_providers.dart';

/// Opens the message thread for one visit as a normal pushed route.
Future<void> openConversation(
  BuildContext context, {
  required String appointmentId,
  required String title,
  required String otherPartyName,
  bool readOnly = false,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => ConversationScreen(
        appointmentId: appointmentId,
        title: title,
        otherPartyName: otherPartyName,
        readOnly: readOnly,
      ),
    ),
  );
}

/// Messages for one visit, oldest at the top. Messages are part of the visit record, so there is
/// no edit, delete, attachment or read receipt.
class ConversationScreen extends ConsumerStatefulWidget {
  final String appointmentId;
  final String title;
  final String otherPartyName;

  /// True for a cancelled visit: history stays visible, sending is closed.
  final bool readOnly;

  const ConversationScreen({
    super.key,
    required this.appointmentId,
    required this.title,
    required this.otherPartyName,
    this.readOnly = false,
  });

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  List<ChatMessage> _pending = const [];
  bool _closed = false;
  String? _notice;
  int _localCounter = 0;

  bool get _readOnly => widget.readOnly || _closed;
  bool get _sending => _pending.any((m) => m.delivery == MessageDelivery.sending);

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (Motion.reduce(context)) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(end, duration: Motion.base, curve: Motion.curve);
      }
    });
  }

  Future<void> _send() async {
    final text = _controller.text;
    if (!canSend(text, sending: _sending)) return;
    final service = ref.read(appointmentMessageServiceProvider);
    final local = ChatMessage(
      key: 'local-${_localCounter++}',
      senderId: service.currentUserId ?? '',
      body: normalizeBody(text),
      createdAt: DateTime.now(),
      delivery: MessageDelivery.sending,
    );
    setState(() {
      _pending = [..._pending, local];
      _notice = null;
    });
    _controller.clear();
    _scrollToEnd();
    await _deliver(local);
  }

  Future<void> _deliver(ChatMessage local) async {
    try {
      final id = await ref.read(appointmentMessageServiceProvider).send(widget.appointmentId, local.body);
      if (!mounted) return;
      _replace(local.key, (m) => m.copyWith(serverId: id, delivery: MessageDelivery.sent));
    } catch (e) {
      if (!mounted) return;
      _replace(local.key, (m) => m.copyWith(delivery: MessageDelivery.failed));
      setState(() {
        _notice = friendlySendError(e);
        if (isClosedError(e)) _closed = true;
      });
    }
  }

  void _replace(String key, ChatMessage Function(ChatMessage) change) {
    setState(() {
      _pending = [for (final m in _pending) m.key == key ? change(m) : m];
    });
  }

  void _retry(ChatMessage failed) {
    if (_sending) return;
    final next = failed.copyWith(delivery: MessageDelivery.sending);
    setState(() {
      _pending = [for (final m in _pending) m.key == failed.key ? next : m];
      _notice = null;
    });
    _deliver(next);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final stream = ref.watch(appointmentMessagesProvider(widget.appointmentId));
    final me = ref.watch(appointmentMessageServiceProvider).currentUserId;

    ref.listen(appointmentMessagesProvider(widget.appointmentId), (_, next) {
      final data = next.valueOrNull;
      if (data == null) return;
      final kept = prunePending(data, _pending);
      if (kept.length != _pending.length) setState(() => _pending = kept);
      _scrollToEnd();
    });

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ResponsiveContent(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
                child: Text(
                  'Messages are part of your visit record. For emergencies call 112.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: stream.when(
                  loading: () => const LoadingState(),
                  error: (e, _) => ErrorState(
                    message: 'Could not load messages. Check your connection and try again.',
                    onRetry: () => ref.invalidate(appointmentMessagesProvider(widget.appointmentId)),
                  ),
                  data: (server) => _Thread(
                    items: groupByDay(mergeMessages(server, _pending), DateTime.now()),
                    me: me,
                    otherPartyName: widget.otherPartyName,
                    controller: _scroll,
                    onRetry: _retry,
                  ),
                ),
              ),
              if (_notice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(_notice!, style: theme.textTheme.bodyMedium?.copyWith(color: p.brick)),
                    ),
                  ),
                ),
              if (_readOnly)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                  child: Text(
                    'This visit was cancelled. You can read earlier messages but not send new ones.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                  ),
                )
              else
                _Composer(
                  controller: _controller,
                  focus: _focus,
                  sending: _sending,
                  onSend: _send,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thread extends StatelessWidget {
  final List<ThreadItem> items;
  final String? me;
  final String otherPartyName;
  final ScrollController controller;
  final ValueChanged<ChatMessage> onRetry;

  const _Thread({
    required this.items,
    required this.me,
    required this.otherPartyName,
    required this.controller,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No messages yet. Write to $otherPartyName about this visit below.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.inkMuted),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.symmetric(vertical: 16),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        if (item.dayLabel != null) return _DayDivider(label: item.dayLabel!);
        final m = item.message!;
        return _MessageBlock(
          key: ValueKey(m.key),
          message: m,
          own: m.senderId == me,
          otherPartyName: otherPartyName,
          onRetry: () => onRetry(m),
        );
      },
    );
  }
}

class _DayDivider extends StatelessWidget {
  final String label;
  const _DayDivider({required this.label});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      header: true,
      label: label,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(child: Divider(height: 1, color: p.hairline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: p.inkMuted)),
            ),
            Expanded(child: Divider(height: 1, color: p.hairline)),
          ],
        ),
      ),
    );
  }
}

class _MessageBlock extends StatelessWidget {
  final ChatMessage message;
  final bool own;
  final String otherPartyName;
  final VoidCallback onRetry;

  const _MessageBlock({
    super.key,
    required this.message,
    required this.own,
    required this.otherPartyName,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final failed = message.delivery == MessageDelivery.failed;
    final sending = message.delivery == MessageDelivery.sending;
    final who = own ? 'You' : otherPartyName;
    final time = timeLabel(message.createdAt);
    final status = failed ? 'Not sent' : (sending ? 'Sending' : time);

    final text = Text(
      message.body,
      style: theme.textTheme.bodyLarge?.copyWith(color: own && sending ? p.inkMuted : p.ink),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Align(
        alignment: own ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
              crossAxisAlignment: own ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  label: '$who, $status: ${message.body}',
                  excludeSemantics: true,
                  child: own
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: p.pineSoft,
                            borderRadius: BorderRadius.circular(6),
                            border: failed ? Border.all(color: p.brick) : null,
                          ),
                          child: text,
                        )
                      : Container(
                          padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
                          decoration: BoxDecoration(border: Border(left: BorderSide(color: p.hairline, width: 2))),
                          child: text,
                        ),
                ),
                const SizedBox(height: 4),
                if (failed)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: p.brick,
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: onRetry,
                    child: const Text('Not sent. Retry'),
                  )
                else
                  Text(
                    status,
                    style: theme.textTheme.labelSmall?.copyWith(color: p.inkMuted),
                  ),
              ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final bool sending;
  final VoidCallback onSend;

  const _Composer({
    required this.controller,
    required this.focus,
    required this.sending,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final text = controller.text;
    final enabled = canSend(text, sending: sending);
    final remaining = remainingChars(text);

    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Semantics(
                  label: 'Write a message',
                  textField: true,
                  child: TextField(
                    controller: controller,
                    focusNode: focus,
                    minLines: 1,
                    maxLines: 5,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [LengthLimitingTextInputFormatter(kMessageLimit)],
                    decoration: const InputDecoration(hintText: 'Write a message'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: enabled ? onSend : null,
                  child: Text(sending ? 'Sending' : 'Send'),
                ),
              ),
            ],
          ),
          if (showCounter(text))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  remaining == 0 ? 'Limit reached. 1000 of 1000 characters.' : '$remaining characters left',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: remaining <= 20 ? p.brick : p.inkMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
