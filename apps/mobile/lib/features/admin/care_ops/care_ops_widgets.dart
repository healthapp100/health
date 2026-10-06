import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/enums.dart';
import 'care_ops_logic.dart';
import 'care_ops_providers.dart';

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

/// Generic "are you sure?" dialog; true only if the user confirmed.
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
        FilledButton(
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
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: onTap == null ? null : const Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          value ?? 'Tap to choose',
          style: value == null
              ? TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)
              : null,
        ),
      ),
    );
  }
}

/// Wraps a modal sheet's content with keyboard-safe padding and scrolling.
class CareSheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const CareSheetFrame({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// "All / Requested / Confirmed ..." filter chips shared by Appointments and Check-ins.
class StatusFilterBar extends StatelessWidget {
  final AppointmentStatus? selected;
  final ValueChanged<AppointmentStatus?> onChanged;
  const StatusFilterBar({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: selected == null,
              onSelected: (_) => onChanged(null),
            ),
          ),
          for (final status in AppointmentStatus.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(appointmentStatusLabel(status)),
                selected: selected == status,
                onSelected: (_) => onChanged(status),
              ),
            ),
        ],
      ),
    );
  }
}

/// Buttons for the legal next statuses of a row. Confirmation for destructive moves is the
/// caller's job via [onPick] (which receives the chosen status).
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
        'This is a final status - it cannot be changed.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final status in next)
          OutlinedButton(
            onPressed: busy ? null : () => onPick(status),
            child: Text(_actionLabel(status)),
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
/// lazily-built list that loads the next page when the user scrolls to the end.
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
          message: 'Could not load this list. ${careOpsErrorMessage(value.error!)}',
          onRetry: () => _safeRefresh(context),
        );
      }
      return const SkeletonList(count: 4);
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: data.items.length + (data.hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= data.items.length) {
                  if (!data.loadingMore) {
                    WidgetsBinding.instance.addPostFrameCallback((_) => onLoadMore());
                  }
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return itemBuilder(context, data.items[index], index);
              },
            ),
    );
  }
}
