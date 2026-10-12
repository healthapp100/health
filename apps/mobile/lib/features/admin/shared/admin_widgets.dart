import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';

/// Small building blocks shared by the staff console screens in this folder tree. They sit on
/// top of the core design system and add only what staff screens repeat: a compact filter pill,
/// a label and value row, a sheet frame, a confirmation dialog and a paging footer.

/// A compact, hover-aware filter pill. Selected pills fill with ink; the rest are hairline.
class FilterPill extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final String? semanticLabel;

  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.semanticLabel,
  });

  @override
  State<FilterPill> createState() => _FilterPillState();
}

class _FilterPillState extends State<FilterPill> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final selected = widget.selected;
    final fg = selected ? p.paper : p.ink;
    final bg = selected
        ? p.ink
        : _hovered
            ? Color.lerp(p.raised, p.pine, 0.06)!
            : p.raised;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.semanticLabel ?? widget.label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Center(
              child: AnimatedContainer(
                duration: Motion.fast,
                curve: Motion.curve,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _focused
                        ? p.turmeric
                        : selected
                            ? p.ink
                            : p.hairline,
                    width: _focused ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 16, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Text(widget.label, style: theme.textTheme.labelMedium?.copyWith(color: fg)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontally scrolling row of filter pills with a consistent gutter.
class FilterBar extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  const FilterBar({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 8),
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A small label with a value beside it, for detail sheets. Values are selectable.
class DetailRow extends StatelessWidget {
  final String label;
  final String? value;
  final double labelWidth;
  const DetailRow(this.label, this.value, {super.key, this.labelWidth = 112});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = value == null || value!.isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: labelWidth, child: Text(label, style: theme.textTheme.bodySmall)),
          Expanded(
            child: SelectableText(
              empty ? 'Not given' : value!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: empty ? Palette.of(context).inkMuted : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Frame for a bottom sheet body: serif title, optional supporting line, scrolls above the
/// keyboard. Put one full-width primary button last in [children].
class SheetFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;
  const SheetFrame({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                if (trailing != null) trailing!,
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: theme.textTheme.bodyMedium?.copyWith(color: Palette.of(context).inkMuted),
              ),
            ],
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Confirmation dialog. Destructive confirmations render the action in brick and stay outlined,
/// so the one filled button on screen is never a destructive one.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool destructive = false,
}) async {
  final p = Palette.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancel', style: TextStyle(color: p.inkMuted)),
        ),
        if (destructive)
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: OutlinedButton.styleFrom(
              foregroundColor: p.brick,
              side: BorderSide(color: p.brick),
            ),
            child: Text(action),
          )
        else
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
      ],
    ),
  );
  return ok == true;
}

/// A small filled dot: turmeric means "look here".
class AttentionDot extends StatelessWidget {
  final double size;
  const AttentionDot({super.key, this.size = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Palette.of(context).turmeric, shape: BoxShape.circle),
    );
  }
}

/// Footer for paged lists: a quiet pulse line while loading, a retry link on failure.
class PagingFooter extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  const PagingFooter({super.key, required this.loading, required this.onRetry, this.error});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(error!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 20),
      child: Center(child: SizedBox(width: 96, child: PulseLine(height: 18, loop: true))),
    );
  }
}

/// Text field with the search icon used across staff lists.
class SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String label;
  final bool autofocus;
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.label = 'Search by name, phone or email',
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(prefixIcon: const Icon(Icons.search, size: 20), labelText: label),
    );
  }
}
