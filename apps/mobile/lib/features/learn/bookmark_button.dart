import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/bookmark_service.dart';
import 'learn_providers.dart';

/// Save toggle for article, blog and topic page screens. The icon flips at once; if the write
/// fails it flips back and says why.
class BookmarkButton extends ConsumerStatefulWidget {
  final BookmarkType type;
  final String contentId;
  const BookmarkButton({super.key, required this.type, required this.contentId});

  @override
  ConsumerState<BookmarkButton> createState() => _BookmarkButtonState();
}

class _BookmarkButtonState extends ConsumerState<BookmarkButton> {
  bool? _optimistic;
  bool _busy = false;

  Future<void> _toggle(bool current) async {
    if (_busy) return;
    final target = !current;
    setState(() {
      _optimistic = target;
      _busy = true;
    });
    final service = ref.read(bookmarkServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (target) {
        await service.save(widget.type, widget.contentId);
      } else {
        await service.remove(widget.type, widget.contentId);
      }
      ref.invalidate(savedItemsProvider);
      ref.invalidate(isSavedProvider);
      if (mounted) setState(() => _optimistic = null);
    } catch (e) {
      if (mounted) setState(() => _optimistic = current);
      final reason = humanizeError(e);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(
            target ? 'Could not save this. $reason' : 'Could not remove this from saved. $reason',
          ),
        ),);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final serverAsync = ref.watch(isSavedProvider((widget.type, widget.contentId)));
    final server = serverAsync.valueOrNull;
    final saved = _optimistic ?? server ?? false;
    final p = Palette.of(context);
    final label = saved ? 'Remove from saved' : 'Save';
    return Semantics(
      toggled: saved,
      child: IconButton(
        tooltip: label,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: AnimatedSwitcher(
          duration: Motion.reduce(context) ? Duration.zero : Motion.fast,
          child: Icon(
            saved ? Icons.bookmark : Icons.bookmark_border,
            key: ValueKey(saved),
            color: saved ? p.pine : p.ink,
          ),
        ),
        onPressed: serverAsync.isLoading && _optimistic == null ? null : () => _toggle(saved),
      ),
    );
  }
}
