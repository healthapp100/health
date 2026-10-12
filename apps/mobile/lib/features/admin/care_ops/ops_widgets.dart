import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';

/// Small building blocks shared by the staff Care, Labs and content consoles: a quiet ledger of
/// ruled rows, text filters with a turmeric underline, grouped form sections and a sticky save bar.

const _tabular = [FontFeature.tabularFigures()];

Color statusDotColor(BuildContext context, StatusTone tone) {
  final p = Palette.of(context);
  return switch (tone) {
    StatusTone.success => p.moss,
    StatusTone.warning => p.turmeric,
    StatusTone.danger => p.brick,
    StatusTone.info => p.sky,
    StatusTone.neutral => p.inkMuted,
  };
}

/// A 7px status dot followed by the status in words, so colour never stands alone.
class StatusDotLabel extends StatelessWidget {
  final String label;
  final StatusTone tone;
  const StatusDotLabel({super.key, required this.label, required this.tone});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Status: $label',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: statusDotColor(context, tone), shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: Palette.of(context).ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text style for times and counts: tabular figures so columns of them line up.
TextStyle? tabularStyle(TextStyle? base) => base?.copyWith(fontFeatures: _tabular);

/// A dense ruled row: hairline underneath, hover wash, keyboard focus colour from the theme.
class LedgerRow extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  const LedgerRow({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? p.pineSoft.withValues(alpha: 0.5) : null,
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      label: semanticLabel,
      container: semanticLabel != null,
      excludeSemantics: semanticLabel != null,
      child: InkWell(
        onTap: onTap,
        mouseCursor: SystemMouseCursors.click,
        hoverColor: p.pine.withValues(alpha: 0.05),
        child: content,
      ),
    );
  }
}

/// Quiet text filters in a row. The active one is set in ink with a turmeric underline.
class QuietFilters<T> extends StatelessWidget {
  final List<(T?, String)> options;
  final T? selected;
  final ValueChanged<T?> onChanged;
  const QuietFilters({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            for (final (value, label) in options)
              Semantics(
                button: true,
                selected: selected == value,
                label: label,
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => onChanged(value),
                  mouseCursor: SystemMouseCursors.click,
                  child: AnimatedContainer(
                    duration: Motion.fast,
                    curve: Motion.curve,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: selected == value ? p.turmeric : p.turmeric.withValues(alpha: 0),
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: selected == value ? p.ink : p.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A labelled group inside a long form: overline, hairline, then the fields.
class FormSection extends StatelessWidget {
  final String title;
  final String? hint;
  final List<Widget> children;
  const FormSection({super.key, required this.title, this.hint, required this.children});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(header: true, child: Overline(title, color: p.ink)),
              const SizedBox(width: 12),
              Expanded(child: Divider(height: 1, color: p.hairline)),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(hint!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 14),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A switch row with a title and one line of explanation, used for publish state.
class SwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const SwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// A text field that shows a live character count under it.
class CountedField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final int? maxLines;
  final int minLines;
  final int? limit;
  final String? hint;
  final ValueChanged<String>? onChanged;
  const CountedField({
    super.key,
    required this.controller,
    required this.label,
    this.maxLines = 1,
    this.minLines = 1,
    this.limit,
    this.hint,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          minLines: minLines,
          maxLines: maxLines,
          textCapitalization: TextCapitalization.sentences,
          onChanged: onChanged,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            alignLabelWithHint: (maxLines ?? 2) > 1,
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final n = value.text.characters.length;
              final over = limit != null && n > limit!;
              return Text(
                limit == null ? '$n characters' : '$n of $limit',
                style: tabularStyle(style)?.copyWith(color: over ? p.brick : p.inkMuted),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Bottom bar that stays put while a long form scrolls: a status line on the left, the one
/// primary action on the right.
class StickySaveBar extends StatelessWidget {
  final String status;
  final String label;
  final bool busy;
  final VoidCallback? onSave;
  const StickySaveBar({
    super.key,
    required this.status,
    required this.label,
    required this.busy,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.raised,
        border: Border(top: BorderSide(color: p.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: busy ? null : onSave,
                child: busy
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: p.inkMuted),
                      )
                    : Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks before throwing away edits. True means leave.
Future<bool> confirmDiscardChanges(BuildContext context) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Discard your changes?'),
      content: const Text('What you changed on this page has not been saved.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep editing')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Palette.of(context).brick),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return leave ?? false;
}

/// Wraps an editor so leaving with unsaved edits asks first.
class UnsavedChangesGuard extends StatelessWidget {
  final bool dirty;
  final Widget child;
  const UnsavedChangesGuard({super.key, required this.dirty, required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await confirmDiscardChanges(context)) navigator.pop();
      },
      child: child,
    );
  }
}

/// Delete confirmation used by the content lists. True means delete.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep it')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Palette.of(context).brick),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Explicit drag handle for reorderable content lists: six dots, grab cursor, 48px target.
class DragHandle extends StatelessWidget {
  final int index;
  const DragHandle({super.key, required this.index});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Drag to reorder',
      child: ReorderableDragStartListener(
        index: index,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: SizedBox(
            width: 40,
            height: 48,
            child: Icon(Icons.drag_indicator, size: 20, color: Palette.of(context).inkMuted),
          ),
        ),
      ),
    );
  }
}

/// A content list row: optional leading cell, title, one quiet line, a status in words and
/// optional trailing actions. Ruled, not boxed.
class CmsRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String statusLabel;
  final StatusTone statusTone;
  final Widget? trailing;
  final VoidCallback onTap;
  const CmsRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    required this.statusLabel,
    required this.statusTone,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LedgerRow(
      padding: EdgeInsets.fromLTRB(leading == null ? 20 : 4, 6, 8, 6),
      semanticLabel: '$title, $statusLabel',
      onTap: onTap,
      child: Row(
        children: [
          if (leading != null) leading!,
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          StatusDotLabel(label: statusLabel, tone: statusTone),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

void showOpsSnack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Opens a modal sheet capped to a readable width on wide windows.
Future<T?> showOpsSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: builder,
  );
}
