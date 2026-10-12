import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/brand.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';

/// Layout shared by every sign-in screen. On wide windows it is two panels: a calm pine panel
/// with the wordmark, one honest line and a large pulse line on the left, the form on the right.
/// On phones it is a single column with the wordmark on top.
class AuthShell extends StatelessWidget {
  final Widget child;
  final bool showBack;
  const AuthShell({super.key, required this.child, this.showBack = false});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final p = Palette.of(context);
    final form = Align(
      alignment: Alignment.center,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(wide ? 48 : 20, wide ? 40 : 8, wide ? 48 : 20, 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!wide) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 24, bottom: 28),
                  child: Wordmark(size: 28),
                ),
              ],
              child,
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: p.paper,
      appBar: showBack ? AppBar() : null,
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  const Expanded(flex: 5, child: _BrandPanel()),
                  Expanded(flex: 5, child: form),
                ],
              )
            : form,
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    // The wordmark and text read from the theme's ink; on the pine panel they need the light tone.
    final onPineText = theme.textTheme.apply(bodyColor: p.onPine, displayColor: p.onPine);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.copyWith(
          titleLarge: theme.textTheme.titleLarge?.copyWith(color: p.onPine),
        ),
      ),
      child: Container(
        color: p.pine,
        padding: const EdgeInsets.fromLTRB(56, 48, 56, 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Wordmark(size: 30),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                'Log your sugar and blood pressure, keep your reports in one place, '
                'and see your care team when you need to.',
                style: onPineText.headlineSmall?.copyWith(height: 1.35),
              ),
            ),
            const SizedBox(height: 40),
            PulseLine(height: 56, color: p.onPine.withValues(alpha: 0.85), strokeWidth: 2),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Screen title and a line of supporting text, in the editorial style.
class AuthHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  const AuthHeading({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: theme.textTheme.displaySmall)),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: theme.textTheme.bodyLarge?.copyWith(color: Palette.of(context).inkMuted),
          ),
        ],
      ],
    );
  }
}

/// Inline error or note shown directly under the field it belongs to. Announced to screen readers.
class AuthMessage extends StatelessWidget {
  final String? error;
  final String? info;
  const AuthMessage({super.key, this.error, this.info});

  @override
  Widget build(BuildContext context) {
    final text = error ?? info;
    if (text == null) return const SizedBox.shrink();
    final p = Palette.of(context);
    final isError = error != null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: isError ? p.brick : p.pine, width: 2)),
          ),
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: isError ? p.brick : p.ink),
          ),
        ),
      ),
    );
  }
}

/// Underlined tab-style switcher. The active tab carries a turmeric tick, as in the rest of the app.
class AuthTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onChanged;
  const AuthTabs({super.key, required this.labels, required this.selected, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                label: labels[i],
                excludeSemantics: true,
                child: InkWell(
                  onTap: onChanged == null ? null : () => onChanged!(i),
                  child: AnimatedContainer(
                    duration: Motion.reduce(context) ? Duration.zero : Motion.fast,
                    curve: Motion.curve,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: i == selected ? p.turmeric : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Text(
                      labels[i],
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: i == selected ? p.ink : p.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Large separated digit boxes driven by one hidden text field, so keyboard entry, paste and
/// SMS or email autofill all behave like a normal text field.
class OtpField extends StatefulWidget {
  final TextEditingController controller;
  final bool hasError;
  final VoidCallback? onSubmitted;
  final int length;
  const OtpField({
    super.key,
    required this.controller,
    this.hasError = false,
    this.onSubmitted,
    this.length = 6,
  });

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  static const _maxLength = 8;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
    _focus.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    _focus.removeListener(_rebuild);
    _focus.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final text = widget.controller.text;
    final count = text.length > widget.length ? text.length : widget.length;
    final focused = _focus.hasFocus;
    final activeIndex = text.length < count ? text.length : count - 1;

    return Semantics(
      label: 'One-time code',
      textField: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _focus.requestFocus(),
        child: SizedBox(
          height: 60,
          child: Stack(
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    maxLength: _maxLength,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    autofillHints: const [AutofillHints.oneTimeCode],
                    enableInteractiveSelection: false,
                    showCursor: false,
                    decoration: const InputDecoration(counterText: '', border: InputBorder.none),
                    onSubmitted: (_) => widget.onSubmitted?.call(),
                  ),
                ),
              ),
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      for (var i = 0; i < count; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: AnimatedContainer(
                            duration: Motion.reduce(context) ? Duration.zero : Motion.fast,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: p.raised,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: widget.hasError
                                    ? p.brick
                                    : (focused && i == activeIndex)
                                        ? p.turmeric
                                        : p.hairline,
                                width: (focused && i == activeIndex) ? 2 : 1,
                              ),
                            ),
                            child: Text(
                              i < text.length ? text[i] : '',
                              style: theme.textTheme.headlineMedium,
                            ),
                          ),
                        ),
                      ],
                    ],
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

/// Small spinner for use inside a filled button while a request is running.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Theme.of(context).colorScheme.onPrimary,
        ),
      );
}
