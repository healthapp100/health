import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';

/// Small building blocks shared by the Care, Labs and Services screens.

/// Opens [uri] in another app, but only for the schemes the caller allows. Anything else, or a
/// failed launch, shows one calm sentence instead of an exception.
Future<void> openExternalLink(
  BuildContext context,
  Uri? uri, {
  Set<String> schemes = const {'https'},
  String failure = 'Could not open that link.',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  if (uri != null && schemes.contains(uri.scheme)) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
  }
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failure)));
}

/// A tel: link with everything but digits and a leading plus removed. Null if nothing is left.
Uri? telUri(String phone) {
  final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.isEmpty) return null;
  return Uri(scheme: 'tel', path: digits);
}

Uri? mailtoUri(String email) {
  final trimmed = email.trim();
  if (!trimmed.contains('@')) return null;
  return Uri(scheme: 'mailto', path: trimmed);
}

/// A web link, accepted only when it is http or https and has a host.
Uri? webUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.host.isEmpty) return null;
  return (uri.scheme == 'https' || uri.scheme == 'http') ? uri : null;
}

/// A status as a small dot and plain words, without a tinted box.
class StatusDot extends StatelessWidget {
  final String label;
  final StatusTone tone;
  const StatusDot({super.key, required this.label, required this.tone});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = switch (tone) {
      StatusTone.success => p.moss,
      StatusTone.warning => p.turmeric,
      StatusTone.danger => p.brick,
      StatusTone.info => p.sky,
      StatusTone.neutral => p.inkMuted,
    };
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tappable line such as a phone number, email or website, with a small icon, a muted label
/// and an underlined value so it reads as a link. At least 48 high.
class ContactRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  const ContactRow({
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
      button: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        hoverColor: p.pine.withValues(alpha: 0.06),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(icon, size: 18, color: p.pine),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: p.pine,
                    decoration: TextDecoration.underline,
                    decorationColor: p.pine.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A full-width text-led row used for the Services directory: a large serif name, one line
/// of description, and an arrow that nudges on hover.
class DirectoryRow extends StatefulWidget {
  final String title;
  final String description;
  final VoidCallback onTap;
  const DirectoryRow({
    super.key,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  State<DirectoryRow> createState() => _DirectoryRowState();
}

class _DirectoryRowState extends State<DirectoryRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final reduce = Motion.reduce(context);
    return Semantics(
      button: true,
      label: '${widget.title}. ${widget.description}',
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : Motion.fast,
          curve: Motion.curve,
          decoration: BoxDecoration(
            color: _hovered ? p.pine.withValues(alpha: 0.05) : p.paper.withValues(alpha: 0),
            border: _focused ? Border.all(color: p.turmeric, width: 2) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title, style: theme.textTheme.headlineSmall),
                          const SizedBox(height: 4),
                          Text(
                            widget.description,
                            style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    AnimatedSlide(
                      duration: reduce ? Duration.zero : Motion.fast,
                      curve: Motion.curve,
                      offset: _hovered ? const Offset(0.25, 0) : Offset.zero,
                      child: Icon(Icons.arrow_forward, size: 20, color: p.pine),
                    ),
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

/// A hairline between directory rows and the page edge, inset to match the row padding.
class HairlineDivider extends StatelessWidget {
  const HairlineDivider({super.key});
  @override
  Widget build(BuildContext context) => Divider(height: 1, color: Palette.of(context).hairline);
}

/// Body for pushed Services sub-screens: a themed app bar, width-constrained content, an optional
/// one-line intro and preface, and the shared loading, error and empty states.
class ServicesPage<T> extends StatelessWidget {
  final String title;
  final String? intro;
  final Widget? preface;
  final AsyncValue<List<T>> data;
  final VoidCallback? onRetry;
  final String emptyTitle;
  final String? emptySubtitle;
  final List<Widget> Function(BuildContext context, List<T> items) builder;

  const ServicesPage({
    super.key,
    required this.title,
    this.intro,
    this.preface,
    required this.data,
    this.onRetry,
    required this.emptyTitle,
    this.emptySubtitle,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final head = <Widget>[
      if (intro != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(intro!, style: theme.textTheme.bodyLarge?.copyWith(color: p.inkMuted)),
        ),
      if (preface != null) Padding(padding: const EdgeInsets.only(bottom: 20), child: preface),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ResponsiveContent(
        child: data.when(
          data: (items) {
            if (items.isEmpty) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  ...head,
                  const SizedBox(height: 24),
                  ActionableEmptyState(title: emptyTitle, subtitle: emptySubtitle),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [...head, ...builder(context, items)],
            );
          },
          loading: () => const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 3)),
          error: (e, _) => ErrorState(message: humanizeError(e), onRetry: onRetry),
        ),
      ),
    );
  }
}
