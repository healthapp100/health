import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/bookmark_service.dart';
import 'learn_providers.dart';

/// The "Saved" tab of Learn: everything the patient bookmarked, newest first.
class SavedTab extends ConsumerStatefulWidget {
  const SavedTab({super.key});

  @override
  ConsumerState<SavedTab> createState() => _SavedTabState();
}

class _SavedTabState extends ConsumerState<SavedTab> {
  // Rows removed in this session, hidden at once while the delete is in flight.
  final Set<String> _removed = {};

  Future<void> _remove(SavedItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(bookmarkServiceProvider);
    setState(() => _removed.add(item.key));
    try {
      await service.remove(item.type, item.contentId);
      ref.invalidate(isSavedProvider);
    } catch (e) {
      if (mounted) setState(() => _removed.remove(item.key));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not remove this. ${humanizeError(e)}')));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Removed "${item.title}" from saved.'),
        action: SnackBarAction(label: 'Undo', onPressed: () => _undo(item)),
      ),);
  }

  Future<void> _undo(SavedItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(bookmarkServiceProvider)
          .save(item.type, item.contentId, createdAt: item.savedAt);
      ref.invalidate(isSavedProvider);
      ref.invalidate(savedItemsProvider);
      if (mounted) setState(() => _removed.remove(item.key));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not restore this. ${humanizeError(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(savedItemsProvider);
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(20),
        child: SkeletonList(count: 3),
      ),
      error: (e, _) => ErrorState(
        message: humanizeError(e),
        onRetry: () => ref.invalidate(savedItemsProvider),
      ),
      data: (items) {
        final visible = items.where((i) => !_removed.contains(i.key)).toList();
        if (visible.isEmpty) {
          return const EmptyState(
            icon: Icons.bookmark_border,
            title: 'Nothing saved yet',
            subtitle: 'Save an article and it will be here.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(savedItemsProvider);
            await ref.read(savedItemsProvider.future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              RuledList(
                children: [
                  for (final item in visible)
                    _SavedRow(
                      key: ValueKey(item.key),
                      item: item,
                      onRemove: () => _remove(item),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SavedRow extends StatelessWidget {
  final SavedItem item;
  final VoidCallback onRemove;
  const _SavedRow({super.key, required this.item, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final route = item.route;
    return Dismissible(
      key: ValueKey('dismiss-${item.key}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        color: p.brick,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          'Remove',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: p.paper),
        ),
      ),
      child: Container(
        color: p.raised,
        child: RuledRow(
          title: item.title,
          subtitle: '${item.type.label}  ·  Saved ${DateFormat('d MMM yyyy').format(item.savedAt.toLocal())}',
          onTap: route == null ? null : () => context.push(route),
          trailing: PopupMenuButton<String>(
            tooltip: 'More actions for ${item.title}',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(Icons.more_vert, size: 20, color: p.inkMuted),
            onSelected: (_) => onRemove(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'remove', child: Text('Remove from saved')),
            ],
          ),
        ),
      ),
    );
  }
}
