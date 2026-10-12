import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/enums.dart';
import 'care_ops_logic.dart';
import 'care_ops_providers.dart';
import 'ops_widgets.dart';

void showCareError(BuildContext context, Object error, {String? rlsMessage}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(careOpsErrorMessage(error, rlsMessage: rlsMessage))),
  );
}

void showCareMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Generic "are you sure?" dialog; true only if the user confirmed. The confirm action is set
/// in brick because everything routed through here cannot be undone.
Future<bool> confirmCareAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Go back')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Palette.of(context).brick),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Date then time picker. Returns null if dismissed. [future] restricts to moments after now.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  DateTime? initial,
  bool future = true,
}) async {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(hours: 1));
  final date = await showDatePicker(
    context: context,
    initialDate: start.isBefore(now) && future ? now : start,
    firstDate: future ? DateTime(now.year, now.month, now.day) : DateTime(now.year - 1),
    lastDate: DateTime(now.year + 2),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
  );
  if (time == null) return null;
  final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (future && !picked.isAfter(DateTime.now())) {
    if (context.mounted) showCareMessage(context, 'Pick a time in the future.');
    return null;
  }
  return picked;
}

/// A tappable form row showing a label and the current value (patient, date, provider...).
class PickerField extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  const PickerField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return Semantics(
      button: onTap != null,
      label: '$label, ${value ?? 'not chosen'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        mouseCursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, size: 20),
            suffixIcon: onTap == null ? null : const Icon(Icons.unfold_more, size: 20),
          ),
          child: Text(
            value ?? 'Choose',
            overflow: TextOverflow.ellipsis,
            style: value == null
                ? theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted)
                : theme.textTheme.bodyMedium,
          ),
        ),
      ),
    );
  }
}

/// Wraps a modal sheet's content with keyboard-safe padding and scrolling. Title in
/// `titleLarge`, fields 12px apart, the primary button last.
class CareSheetFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  const CareSheetFrame({super.key, required this.title, this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 4,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(header: true, child: Text(title, style: theme.textTheme.titleLarge)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A label over a value in a detail sheet.
class DetailLine extends StatelessWidget {
  final String label;
  final String value;
  const DetailLine({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Overline(label),
          const SizedBox(height: 2),
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Date over time, both in tabular figures, as the leading cell of a ledger row.
class WhenCell extends StatelessWidget {
  final DateTime when;
  final double width;
  const WhenCell({super.key, required this.when, this.width = 72});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = when.toLocal();
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(DateFormat('d MMM').format(local), style: tabularStyle(theme.textTheme.labelLarge)),
          Text(
            DateFormat('h:mm a').format(local).toLowerCase(),
            style: tabularStyle(theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

/// Quiet status filters shared by Appointments and Check-ins.
class StatusFilterBar extends StatelessWidget {
  final AppointmentStatus? selected;
  final ValueChanged<AppointmentStatus?> onChanged;
  const StatusFilterBar({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return QuietFilters<AppointmentStatus>(
      selected: selected,
      onChanged: onChanged,
      options: [
        (null, 'All'),
        for (final status in AppointmentStatus.values) (status, appointmentStatusLabel(status)),
      ],
    );
  }
}

/// The legal next statuses of a row. The first forward step is the single primary button; the
/// others are quiet text buttons, and the ones that cannot be undone are set in brick.
/// Confirmation is the caller's job via [onPick].
class StatusActions extends StatelessWidget {
  final AppointmentStatus current;
  final bool busy;
  final ValueChanged<AppointmentStatus> onPick;
  const StatusActions({super.key, required this.current, required this.busy, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final next = allowedNextStatuses(current);
    if (next.isEmpty) {
      return Text(
        'This status is final and cannot be changed.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    final forward = next.where((s) => !statusNeedsConfirmation(s)).toList();
    final primary = forward.isEmpty ? null : forward.first;
    final rest = [
      for (final s in next)
        if (s != primary) s,
    ];
    final brick = Palette.of(context).brick;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (primary != null)
          FilledButton(
            onPressed: busy ? null : () => onPick(primary),
            child: Text(_actionLabel(primary)),
          ),
        if (rest.isNotEmpty)
          Wrap(
            spacing: 4,
            children: [
              for (final status in rest)
                TextButton(
                  style: statusNeedsConfirmation(status)
                      ? TextButton.styleFrom(foregroundColor: brick)
                      : null,
                  onPressed: busy ? null : () => onPick(status),
                  child: Text(_actionLabel(status)),
                ),
            ],
          ),
      ],
    );
  }

  static String _actionLabel(AppointmentStatus status) => switch (status) {
        AppointmentStatus.confirmed => 'Confirm',
        AppointmentStatus.inProgress => 'Start',
        AppointmentStatus.completed => 'Mark completed',
        AppointmentStatus.noShow => 'Mark no-show',
        AppointmentStatus.cancelled => 'Cancel',
        AppointmentStatus.requested => 'Requested',
      };
}

/// Loading / error / empty / data states for a [PagedNotifier] list, with pull-to-refresh and a
/// lazily-built ruled list that loads the next page when the user scrolls to the end. Rows do not
/// stagger in: these lists can be long and staff scan them, not watch them.
class PagedListBody<T> extends StatelessWidget {
  final AsyncValue<PagedState<T>> value;
  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final String emptyTitle;
  final String? emptySubtitle;
  final IconData emptyIcon;

  const PagedListBody({
    super.key,
    required this.value,
    required this.onRefresh,
    required this.onLoadMore,
    required this.itemBuilder,
    required this.emptyTitle,
    this.emptySubtitle,
    this.emptyIcon = Icons.inbox_outlined,
  });

  Future<void> _safeRefresh(BuildContext context) async {
    try {
      await onRefresh();
    } catch (e) {
      if (context.mounted) showCareError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = value.valueOrNull;
    if (data == null) {
      if (value.hasError) {
        return ErrorState(
          message: careOpsErrorMessage(value.error!),
          onRetry: () => _safeRefresh(context),
        );
      }
      return const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 4));
    }
    return RefreshIndicator(
      onRefresh: () => _safeRefresh(context),
      child: data.items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 64),
                EmptyState(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: data.items.length + (data.hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= data.items.length) {
                  if (!data.loadingMore) {
                    WidgetsBinding.instance.addPostFrameCallback((_) => onLoadMore());
                  }
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: SizedBox(width: 100, child: PulseLine(height: 18, loop: true))),
                  );
                }
                return itemBuilder(context, data.items[index], index);
              },
            ),
    );
  }
}
