import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/vital.dart';
import 'log_vital_sheet.dart';
import 'track_providers.dart';

const _switcherMetrics = [
  (VitalMetric.bloodGlucose, 'Glucose'),
  (VitalMetric.systolicBp, 'Systolic'),
  (VitalMetric.diastolicBp, 'Diastolic'),
  (VitalMetric.weightKg, 'Weight'),
  (VitalMetric.heartRate, 'Heart rate'),
];

void openVitalDetail(BuildContext context, String metricType) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => VitalDetailScreen(metricType: metricType)),
  );
}

String _fmt(double v) => v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 1);

/// Trend and history for one vital, with a switcher to move between metrics without going back.
class VitalDetailScreen extends ConsumerStatefulWidget {
  final String metricType;
  const VitalDetailScreen({super.key, required this.metricType});

  @override
  ConsumerState<VitalDetailScreen> createState() => _VitalDetailScreenState();
}

class _VitalDetailScreenState extends ConsumerState<VitalDetailScreen> {
  late String _metric = widget.metricType;

  String get _label => _switcherMetrics.firstWhere((m) => m.$1 == _metric).$2;

  @override
  Widget build(BuildContext context) {
    final trendAsync = ref.watch(vitalTrendProvider(_metric));
    final theme = Theme.of(context);
    final p = Palette.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Readings')),
      body: ResponsiveContent(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Semantics(
              container: true,
              label: 'Choose a measurement',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in _switcherMetrics)
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: _metric == m.$1,
                      onSelected: (_) => setState(() => _metric = m.$1),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            trendAsync.when(
              data: (points) {
                if (points.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: ActionableEmptyState(
                      icon: Icons.show_chart,
                      title: 'No ${_label.toLowerCase()} readings yet',
                      subtitle: 'Add your first reading and the trend will draw here.',
                      actionLabel: 'Add a reading',
                      onAction: () => showLogVitalSheet(context, ref),
                    ),
                  );
                }
                final latest = points.last;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Overline('Latest'),
                    const SizedBox(height: 6),
                    Semantics(
                      label: '$_label ${_fmt(latest.value)} ${latest.unit}, '
                          '${DateFormat('d MMMM, h:mm a').format(latest.recordedAt)}',
                      excludeSemantics: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(_fmt(latest.value), style: theme.textTheme.displayMedium),
                          const SizedBox(width: 8),
                          Text(latest.unit, style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted)),
                        ],
                      ),
                    ),
                    Text(
                      DateFormat('EEE, d MMM, h:mm a').format(latest.recordedAt),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 20),
                    _TrendChart(points: points, label: _label),
                    const SizedBox(height: 32),
                    SectionHeader(
                      title: 'History',
                      subtitle: points.length > 100
                          ? 'Showing the latest 100 of ${points.length} readings'
                          : null,
                    ),
                    // The stream is already capped across all metrics (see
                    // VitalsService.watchOwnVitals); show only the latest 100 of this metric.
                    RuledList(
                      children: [
                        for (final v in points.reversed.take(100))
                          RuledRow(
                            title: '${_fmt(v.value)} ${v.unit}',
                            subtitle: DateFormat('EEE, d MMM, h:mm a').format(v.recordedAt),
                          ),
                      ],
                    ),
                  ],
                );
              },
              loading: () => const SizedBox(height: 240, child: LoadingState()),
              error: (e, _) => ErrorState(message: humanizeError(e)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hairline chart: a light horizontal grid, a plain line, small points and a marked last value.
/// It has a spoken summary because the picture alone is no use to a screen reader.
class _TrendChart extends StatelessWidget {
  final List<Vital> points;
  final String label;
  const _TrendChart({required this.points, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final values = points.map((e) => e.value).toList();
    var minV = values.reduce((a, b) => a < b ? a : b);
    var maxV = values.reduce((a, b) => a > b ? a : b);
    if (minV == maxV) {
      minV -= 1;
      maxV += 1;
    }
    final pad = (maxV - minV) * 0.15;
    final minY = minV - pad;
    final maxY = maxV + pad;
    final interval = (maxY - minY) / 4;
    final lastIndex = points.length - 1;
    final spots = [for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].value)];
    final showAllDots = points.length <= 31;
    final unit = points.last.unit;
    final summary = '$label chart of ${points.length} readings from '
        '${DateFormat('d MMM').format(points.first.recordedAt)} to '
        '${DateFormat('d MMM').format(points.last.recordedAt)}. '
        'Lowest ${_fmt(minV)}, highest ${_fmt(maxV)}, latest ${_fmt(points.last.value)} $unit.';
    final axisStyle = theme.textTheme.bodySmall;

    return Semantics(
      label: summary,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 240,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: lastIndex == 0 ? 1 : lastIndex.toDouble(),
            minY: minY,
            maxY: maxY,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: interval,
              getDrawingHorizontalLine: (_) => FlLine(color: p.hairline, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 40,
                  interval: interval,
                  getTitlesWidget: (value, meta) {
                    if (value == meta.min || value == meta.max) return const SizedBox.shrink();
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      child: Text(value.toStringAsFixed(0), style: axisStyle),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  interval: lastIndex == 0 ? 1 : lastIndex.toDouble(),
                  getTitlesWidget: (value, meta) {
                    final i = value.round();
                    if (i < 0 || i > lastIndex) return const SizedBox.shrink();
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      child: Text(DateFormat('d MMM').format(points[i].recordedAt), style: axisStyle),
                    );
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => p.ink,
                getTooltipItems: (touched) => [
                  for (final t in touched)
                    LineTooltipItem(
                      '${_fmt(t.y)} $unit\n${DateFormat('d MMM, h:mm a').format(points[t.x.round()].recordedAt)}',
                      theme.textTheme.labelMedium!.copyWith(color: p.paper),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: false,
                barWidth: 1.8,
                color: p.pine,
                dotData: FlDotData(
                  show: true,
                  checkToShowDot: (spot, _) => showAllDots || spot.x == lastIndex,
                  getDotPainter: (spot, percent, bar, index) {
                    final isLast = spot.x == lastIndex;
                    return FlDotCirclePainter(
                      radius: isLast ? 5 : 2.5,
                      color: isLast ? p.pine : p.raised,
                      strokeWidth: isLast ? 2.5 : 1.5,
                      strokeColor: isLast ? p.raised : p.pine,
                    );
                  },
                ),
                belowBarData: BarAreaData(show: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
