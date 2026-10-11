import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/enums.dart';
import '../theme/app_theme.dart';

/// The app's shared building blocks. Screens compose these instead of styling Material widgets
/// by hand, so every tab reads as one printed, calm interface: hairline rules, serif numerals,
/// sparse colour, and motion that is short and respects the OS "reduce motion" setting.

// ---------------------------------------------------------------------------------------------
// Signature motif: the pulse line
// ---------------------------------------------------------------------------------------------

/// A single flat line with one heartbeat blip. It is the app's quiet signature: it underlines
/// page titles, stands in for spinners and illustrates empty states. When [animate] is true it
/// draws itself once (or loops, for [loop]) unless the user asked for reduced motion.
class PulseLine extends StatefulWidget {
  final double width;
  final double height;
  final Color? color;
  final double strokeWidth;
  final bool animate;
  final bool loop;

  const PulseLine({
    super.key,
    this.width = double.infinity,
    this.height = 20,
    this.color,
    this.strokeWidth = 1.6,
    this.animate = true,
    this.loop = false,
  });

  @override
  State<PulseLine> createState() => _PulseLineState();
}

class _PulseLineState extends State<PulseLine> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.loop ? const Duration(milliseconds: 1800) : Motion.slow * 2,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animate || Motion.reduce(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      widget.loop ? _controller.repeat() : _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Palette.of(context).hairline;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = widget.width.isFinite
              ? widget.width
              : (constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0);
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              size: Size(width, widget.height),
              painter: _PulsePainter(
                progress: Curves.easeInOutCubic.transform(_controller.value),
                color: color,
                strokeWidth: widget.strokeWidth,
                loop: widget.loop,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;
  final bool loop;
  _PulsePainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
    required this.loop,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final mid = size.height / 2;
    final amp = size.height * 0.46;
    // The blip sits about a third of the way along; the rest is a straight baseline.
    final bx = w * 0.32;
    final u = math.min(w * 0.18, 70.0);
    final path = Path()
      ..moveTo(0, mid)
      ..lineTo(bx - u * 0.55, mid)
      ..lineTo(bx - u * 0.35, mid - amp * 0.28)
      ..lineTo(bx - u * 0.15, mid)
      ..lineTo(bx, mid)
      ..lineTo(bx + u * 0.12, mid + amp * 0.35)
      ..lineTo(bx + u * 0.3, mid - amp)
      ..lineTo(bx + u * 0.5, mid + amp * 0.55)
      ..lineTo(bx + u * 0.64, mid)
      ..lineTo(bx + u * 0.9, mid)
      ..lineTo(bx + u * 1.1, mid - amp * 0.22)
      ..lineTo(bx + u * 1.3, mid)
      ..lineTo(w, mid);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metric = path.computeMetrics().first;
    if (loop) {
      // A short bright segment travelling along a faint full line.
      canvas.drawPath(path, paint..color = color.withValues(alpha: 0.25));
      final len = metric.length;
      final head = len * progress;
      final tail = math.max(0.0, head - len * 0.28);
      canvas.drawPath(metric.extractPath(tail, head), paint..color = color);
    } else {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.progress != progress || old.color != color || old.strokeWidth != strokeWidth;
}

// ---------------------------------------------------------------------------------------------
// Typography helpers
// ---------------------------------------------------------------------------------------------

/// Small uppercase label that sits above a heading or a value. Editorial, not decorative.
class Overline extends StatelessWidget {
  final String text;
  final Color? color;
  const Overline(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text.toUpperCase(),
      style: theme.textTheme.labelSmall?.copyWith(
        letterSpacing: 1.3,
        fontWeight: FontWeight.w700,
        color: color ?? Palette.of(context).inkMuted,
      ),
    );
  }
}

/// Top-of-screen title block for tab roots and full pages: optional overline, a large serif
/// title, an optional line of supporting text and the pulse line drawn underneath.
class PageHeader extends StatelessWidget {
  final String? overline;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final bool showPulse;

  const PageHeader({
    super.key,
    this.overline,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 8),
    this.showPulse = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (overline != null) ...[Overline(overline!), const SizedBox(height: 6)],
                    Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.headlineMedium),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodyMedium?.copyWith(color: Palette.of(context).inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (showPulse) ...[
            const SizedBox(height: 14),
            const PulseLine(height: 16),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Surfaces and interaction
// ---------------------------------------------------------------------------------------------

/// A surface that responds to a mouse and to the keyboard as well as to touch: the border
/// darkens and the fill lifts on hover, a turmeric ring shows on keyboard focus, and the press
/// state sinks by a pixel. Touch users just see the ripple.
class HoverSurface extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color? color;
  final bool bordered;
  final String? semanticLabel;

  const HoverSurface({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.color,
    this.bordered = true,
    this.semanticLabel,
  });

  @override
  State<HoverSurface> createState() => _HoverSurfaceState();
}

class _HoverSurfaceState extends State<HoverSurface> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final interactive = widget.onTap != null || widget.onLongPress != null;
    final base = widget.color ?? p.raised;
    final fill = _hovered && interactive ? Color.lerp(base, p.pine, 0.045)! : base;
    final borderColor = _focused
        ? p.turmeric
        : _hovered && interactive
            ? p.inkMuted.withValues(alpha: 0.55)
            : p.hairline;

    final body = AnimatedContainer(
      duration: Motion.fast,
      curve: Motion.curve,
      transform: Matrix4.translationValues(0, _pressed ? 1 : 0, 0),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: widget.borderRadius,
        border: widget.bordered || _focused
            ? Border.all(color: borderColor, width: _focused ? 2 : 1)
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: widget.borderRadius,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onHighlightChanged: (v) => setState(() => _pressed = v),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );

    if (!interactive) return body;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      container: widget.semanticLabel != null,
      excludeSemantics: widget.semanticLabel != null,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        child: body,
      ),
    );
  }
}

/// The standard content block: raised paper, hairline border, 12px corners. Use instead of
/// `Card` + `Padding` when a block is read as one unit.
class AppCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final String? semanticLabel;

  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    return HoverSurface(
      onTap: onTap,
      padding: padding,
      color: color,
      semanticLabel: semanticLabel,
      child: child,
    );
  }
}

/// A grouped list: one bordered block whose rows are separated by hairlines, instead of a stack
/// of separate cards. Far calmer to scan than repeated boxes.
class RuledList extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry margin;
  const RuledList({super.key, required this.children, this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.raised,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.hairline),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, color: p.hairline),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One row inside a [RuledList] (or anywhere): title, optional subtitle, optional trailing.
class RuledRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  const RuledRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(color: destructive ? p.brick : p.ink),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          if (trailing == null && onTap != null)
            Icon(Icons.chevron_right, size: 20, color: p.inkMuted),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      hoverColor: p.pine.withValues(alpha: 0.05),
      child: row,
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Loading
// ---------------------------------------------------------------------------------------------

/// A single placeholder bar, the building block of skeleton loading states. The shimmer is a
/// slow breathe between two paper tones, and is still when reduced motion is requested.
class SkeletonLine extends StatefulWidget {
  final double width;
  final double height;
  final BorderRadiusGeometry borderRadius;

  const SkeletonLine({
    super.key,
    this.width = double.infinity,
    this.height = 14,
    this.borderRadius = const BorderRadius.all(Radius.circular(5)),
  });

  @override
  State<SkeletonLine> createState() => _SkeletonLineState();
}

class _SkeletonLineState extends State<SkeletonLine> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduce(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            color: Color.lerp(p.sunken, p.hairline, _controller.value * 0.6),
          ),
        ),
      ),
    );
  }
}

/// A skeleton shaped like a list row, so loading previews the layout that is about to arrive.
class SkeletonCard extends StatelessWidget {
  final bool withLeadingCircle;
  const SkeletonCard({super.key, this.withLeadingCircle = true});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          if (withLeadingCircle) ...[
            const SkeletonLine(
              width: 40,
              height: 40,
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
            const SizedBox(width: 16),
          ],
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonLine(width: 160),
                SizedBox(height: 10),
                SkeletonLine(width: 100, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A short vertical list of [SkeletonCard]s, the drop-in loading state for list screens.
class SkeletonList extends StatelessWidget {
  final int count;
  const SkeletonList({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        count,
        (i) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: SkeletonCard(),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Status
// ---------------------------------------------------------------------------------------------

enum StatusTone { success, warning, danger, info, neutral }

/// Central status to tone mapping so every screen colours the same status the same way.
StatusTone appointmentStatusTone(AppointmentStatus status) => switch (status) {
      AppointmentStatus.requested => StatusTone.warning,
      AppointmentStatus.confirmed => StatusTone.info,
      AppointmentStatus.inProgress => StatusTone.info,
      AppointmentStatus.completed => StatusTone.success,
      AppointmentStatus.cancelled => StatusTone.neutral,
      AppointmentStatus.noShow => StatusTone.danger,
    };

String appointmentStatusLabel(AppointmentStatus status) => switch (status) {
      AppointmentStatus.requested => 'Requested',
      AppointmentStatus.confirmed => 'Confirmed',
      AppointmentStatus.inProgress => 'In progress',
      AppointmentStatus.completed => 'Completed',
      AppointmentStatus.cancelled => 'Cancelled',
      AppointmentStatus.noShow => 'No-show',
    };

StatusTone labOrderStatusTone(LabOrderStatus status) => switch (status) {
      LabOrderStatus.ordered => StatusTone.warning,
      LabOrderStatus.sampleCollected => StatusTone.info,
      LabOrderStatus.inLab => StatusTone.info,
      LabOrderStatus.reported => StatusTone.success,
      LabOrderStatus.cancelled => StatusTone.neutral,
    };

String labOrderStatusLabel(LabOrderStatus status) => switch (status) {
      LabOrderStatus.ordered => 'Ordered',
      LabOrderStatus.sampleCollected => 'Sample collected',
      LabOrderStatus.inLab => 'In lab',
      LabOrderStatus.reported => 'Reported',
      LabOrderStatus.cancelled => 'Cancelled',
    };

/// Status shown as a coloured dot plus a text label in a quiet bordered tag. The words always
/// ship with the colour, so it never relies on colour alone (WCAG 1.4.1), and both come from
/// theme tokens so contrast holds in dark mode.
class StatusChip extends StatelessWidget {
  final String label;
  final StatusTone tone;
  const StatusChip({super.key, required this.label, this.tone = StatusTone.neutral});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (dot, tint) = switch (tone) {
      StatusTone.success => (p.moss, p.mossSoft),
      StatusTone.warning => (p.turmeric, p.turmericSoft),
      StatusTone.danger => (p.brick, p.brickSoft),
      StatusTone.info => (p.sky, p.skySoft),
      StatusTone.neutral => (p.inkMuted, p.sunken),
    };
    return Semantics(
      label: 'Status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.ink,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Sections, metrics, empty states
// ---------------------------------------------------------------------------------------------

/// Section title in the editorial style: an overline that runs into a hairline, with an
/// optional "See all" link at the far end.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;

  const SectionHeader({super.key, required this.title, this.subtitle, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Semantics(header: true, child: Overline(title, color: p.ink)),
              const SizedBox(width: 12),
              Expanded(child: Divider(height: 1, color: p.hairline)),
              if (onSeeAll != null) ...[
                const SizedBox(width: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onSeeAll,
                  child: const Text('See all'),
                ),
              ],
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// Axis-free trend line for a metric tile: a thin stroke with the latest reading marked by a
/// dot, no fill. Distinct from the full chart on the Track screen, which keeps axes.
class Sparkline extends StatelessWidget {
  final List<double> values;
  final Color color;
  const Sparkline({super.key, required this.values, required this.color});

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return const SizedBox.shrink();
    }
    final spots = values.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value)).toList();
    final lastIndex = spots.length - 1;
    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        lineTouchData: const LineTouchData(enabled: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.2,
            preventCurveOverShooting: true,
            barWidth: 1.8,
            color: color,
            dotData: FlDotData(
              show: true,
              checkToShowDot: (spot, _) => spot.x == lastIndex,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: 3.5,
                color: color,
                strokeWidth: 2,
                strokeColor: Palette.of(context).raised,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A glanceable metric: small overline label, the value as a large serif numeral with its unit
/// beside it, a hairline trend and an optional status. No icon bubble; the number is the hero.
class MetricSummaryCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final List<double>? trend;
  final Color accentColor;
  final StatusTone? statusTone;
  final String? statusLabel;
  final VoidCallback? onTap;

  const MetricSummaryCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.accentColor,
    this.trend,
    this.statusTone,
    this.statusLabel,
    this.onTap,
  });

  /// A trend line says "rising" or "falling" visually, which a screen-reader user cannot see, so
  /// the merged semantic label spells it out in words.
  String? get _trendDirection {
    if (trend == null || trend!.length < 2) return null;
    final delta = trend!.last - trend!.first;
    if (delta.abs() < 0.01) return 'steady over recent readings';
    return delta > 0 ? 'trending up over recent readings' : 'trending down over recent readings';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semanticLabel = [
      label,
      '$value $unit',
      if (statusLabel != null) statusLabel!,
      if (_trendDirection != null) _trendDirection!,
    ].join(', ');

    return AppCard(
      onTap: onTap,
      semanticLabel: semanticLabel,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Overline(label)),
              if (statusLabel != null)
                StatusChip(label: statusLabel!, tone: statusTone ?? StatusTone.neutral),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: theme.textTheme.displaySmall),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  unit,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (trend != null && trend!.length >= 2) ...[
            const SizedBox(height: 10),
            SizedBox(height: 30, child: Sparkline(values: trend!, color: accentColor)),
          ],
        ],
      ),
    );
  }
}

/// Empty state with an optional primary action. A resting pulse line stands in for the usual
/// big icon in a circle: it says "nothing yet" without looking like every other app.
class ActionableEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const ActionableEmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 180, child: PulseLine(height: 28)),
              const SizedBox(height: 20),
              Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(color: Palette.of(context).inkMuted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Motion
// ---------------------------------------------------------------------------------------------

/// Staggered fade and short rise for list items, run once per item. Delay is capped so a long
/// list never leaves its last rows waiting, and nothing moves when reduced motion is on.
class AnimatedListEntry extends StatefulWidget {
  final int index;
  final Widget child;
  const AnimatedListEntry({super.key, required this.index, required this.child});

  @override
  State<AnimatedListEntry> createState() => _AnimatedListEntryState();
}

class _AnimatedListEntryState extends State<AnimatedListEntry> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    final curved = CurvedAnimation(parent: _controller, curve: Motion.curve);
    _fade = curved;
    _slide = Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduce(context)) {
      _controller.value = 1;
      return;
    }
    final delayMs = (widget.index * 35).clamp(0, 280);
    Future.delayed(Duration(milliseconds: delayMs), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// A primary action that turns into a tick and a short confirmation on success, so the tap
/// itself has a visible result. [onPressed] returns `true` on success.
class AnimatedConfirmButton extends StatefulWidget {
  final String label;
  final String successLabel;
  final Future<bool> Function() onPressed;
  final bool enabled;

  /// Called after the tick has been shown, e.g. to close the sheet the button lives in, once the
  /// person has actually seen the confirmation.
  final VoidCallback? onSuccessComplete;

  const AnimatedConfirmButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.successLabel = 'Done',
    this.enabled = true,
    this.onSuccessComplete,
  });

  @override
  State<AnimatedConfirmButton> createState() => _AnimatedConfirmButtonState();
}

enum _ButtonPhase { idle, loading, success }

class _AnimatedConfirmButtonState extends State<AnimatedConfirmButton> {
  _ButtonPhase _phase = _ButtonPhase.idle;

  Future<void> _handleTap() async {
    setState(() => _phase = _ButtonPhase.loading);
    bool success;
    try {
      success = await widget.onPressed();
    } catch (_) {
      success = false;
    }
    if (!mounted) return;
    if (success) {
      setState(() => _phase = _ButtonPhase.success);
      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
      widget.onSuccessComplete?.call();
      if (mounted) setState(() => _phase = _ButtonPhase.idle);
    } else {
      setState(() => _phase = _ButtonPhase.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: (widget.enabled && _phase == _ButtonPhase.idle) ? _handleTap : null,
      child: AnimatedSwitcher(
        duration: Motion.fast,
        child: switch (_phase) {
          _ButtonPhase.idle => Text(widget.label, key: const ValueKey('idle')),
          _ButtonPhase.loading => SizedBox(
              key: const ValueKey('loading'),
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          _ButtonPhase.success => Row(
              key: const ValueKey('success'),
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check, size: 18),
                const SizedBox(width: 6),
                Text(widget.successLabel),
              ],
            ),
        },
      ),
    );
  }
}
