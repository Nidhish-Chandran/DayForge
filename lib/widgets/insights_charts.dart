import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/analytics_models.dart';
import '../models/dashboard_summary.dart';
import '../models/focus_models.dart';
import '../models/task_models.dart';
import '../theme/app_theme.dart';

/// Shared card wrapper for every chart on the Insights screen.
class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.legend,
    this.height = 190,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? legend;
  final double height;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(subtitle, style: textTheme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(height: height, width: double.infinity, child: child),
            if (legend != null) ...[
              const SizedBox(height: AppSpacing.xs),
              legend!,
            ],
          ],
        ),
      ),
    );
  }
}

class _ChartEmptyState extends StatelessWidget {
  const _ChartEmptyState(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall,
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow(this.items);

  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: item.$1,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 4),
              Text(item.$2, style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
      ],
    );
  }
}

String _shortAxisDate(DateTime date) => '${date.month}/${date.day}';

/// 1. Habit daily completion percentage line chart.
class HabitCompletionTrendChart extends StatelessWidget {
  const HabitCompletionTrendChart({super.key, required this.points});

  final List<DailyHabitPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spots = <FlSpot>[];
    for (var i = 0; i < points.length; i++) {
      final pct = points[i].completionPercent;
      if (pct != null) {
        spots.add(FlSpot(i.toDouble(), pct));
      }
    }

    return ChartCard(
      title: 'Daily habit completion',
      subtitle: 'Percentage of scheduled, non-paused habits completed each day',
      child: spots.isEmpty
          ? const _ChartEmptyState('No applicable habit data in this range.')
          : LineChart(
              LineChartData(
                minY: 0,
                maxY: 100,
                minX: 0,
                maxX: math.max(1, points.length - 1).toDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: 25,
                      getTitlesWidget: (value, _) => Text(
                        '${value.toInt()}%',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: math.max(1, (points.length / 5).ceil()).toDouble(),
                      getTitlesWidget: (value, _) {
                        final idx = value.round();
                        if (idx < 0 || idx >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          _shortAxisDate(points[idx].date),
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                      final idx = spot.x.round().clamp(0, points.length - 1);
                      final point = points[idx];
                      return LineTooltipItem(
                        '${_shortAxisDate(point.date)}: ${spot.y.round()}%\n'
                        '${point.completed}/${point.applicableDenominator} done',
                        TextStyle(
                          color: scheme.onSurface,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: false,
                    color: scheme.primary,
                    barWidth: 2.4,
                    dotData: FlDotData(show: spots.length <= 31),
                    belowBarData: BarAreaData(
                      show: true,
                      color: scheme.primary.withValues(alpha: 0.12),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// 2. Habit-by-habit consistency bar chart.
class HabitConsistencyBarChart extends StatelessWidget {
  const HabitConsistencyBarChart({super.key, required this.items});

  final List<HabitConsistencyItem> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ranked = items
        .where((i) => i.completionPercent != null)
        .take(6)
        .toList();

    return ChartCard(
      title: 'Habit consistency',
      subtitle: 'Completion rate across active habits (top 6 shown)',
      child: ranked.isEmpty
          ? const _ChartEmptyState('Complete or track habits to compare rates.')
          : BarChart(
              BarChartData(
                maxY: 100,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: 25,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}%',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= ranked.length) {
                          return const SizedBox.shrink();
                        }
                        final name = ranked[idx].title;
                        final short =
                            name.length > 7 ? '${name.substring(0, 6)}…' : name;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            short,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItem: (group, _, rod, _) {
                      final item = ranked[group.x];
                      return BarTooltipItem(
                        '${item.title}\n${rod.toY.round()}% '
                        '(${item.completed}/${item.applicableDenominator})',
                        TextStyle(color: scheme.onSurface, fontSize: 11),
                      );
                    },
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < ranked.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: ranked[i].completionPercent ?? 0,
                          width: 18,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                          color: scheme.primary,
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }
}

/// 3. Habit time investment bar chart (daily or weekly buckets on long ranges).
class HabitTimeBarChart extends StatelessWidget {
  const HabitTimeBarChart({super.key, required this.points});

  final List<DailyHabitPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final useWeekly = points.length > 35;
    final buckets = _bucketHabitMinutes(points, weekly: useWeekly);
    final maxMinutes = buckets.fold<int>(
      0,
      (prev, item) => math.max(prev, item.$2),
    );

    return ChartCard(
      title: 'Habit time investment',
      subtitle: useWeekly
          ? 'Actual minutes logged per week'
          : 'Actual minutes logged per day',
      child: maxMinutes == 0
          ? const _ChartEmptyState('No habit duration logged in this range.')
          : BarChart(
              BarChartData(
                maxY: math.max(10, (maxMinutes * 1.2)).ceilToDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}m',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval:
                          math.max(1, (buckets.length / 5).ceil()).toDouble(),
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= buckets.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          buckets[idx].$1,
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItem: (group, _, rod, _) {
                      final entry = buckets[group.x];
                      return BarTooltipItem(
                        '${entry.$1}: ${DateFormatting.formatMinutesCompact(entry.$2)}',
                        TextStyle(color: scheme.onSurface, fontSize: 11),
                      );
                    },
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < buckets.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: buckets[i].$2.toDouble(),
                          width: buckets.length > 20 ? 6 : 12,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                          color: scheme.primary.withValues(alpha: 0.85),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  List<(String, int)> _bucketHabitMinutes(
    List<DailyHabitPoint> source, {
    required bool weekly,
  }) {
    if (!weekly) {
      return [
        for (final p in source) (_shortAxisDate(p.date), p.actualMinutes),
      ];
    }
    final result = <(String, int)>[];
    for (var i = 0; i < source.length; i += 7) {
      final chunk = source.sublist(i, math.min(i + 7, source.length));
      final sum = chunk.fold<int>(0, (acc, p) => acc + p.actualMinutes);
      result.add((_shortAxisDate(chunk.first.date), sum));
    }
    return result;
  }
}

/// 4. Habit status distribution donut chart.
class HabitStatusPieChart extends StatelessWidget {
  const HabitStatusPieChart({super.key, required this.summary});

  final HabitAnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final entries = <(String, int, Color)>[
      ('Completed', summary.completed, semantic.success),
      ('Partial', summary.partial, semantic.warning),
      ('Skipped', summary.skipped, scheme.onSurfaceVariant),
      ('Missed', summary.missed, semantic.error),
      ('Pending', summary.pending, semantic.border),
    ].where((e) => e.$2 > 0).toList();

    return ChartCard(
      title: 'Habit status distribution',
      subtitle: 'Breakdown of scheduled, non-paused occurrences',
      height: 170,
      legend: _LegendRow([
        for (final entry in entries) (entry.$3, '${entry.$1} (${entry.$2})'),
      ]),
      child: entries.isEmpty
          ? const _ChartEmptyState('No scheduled habit occurrences yet.')
          : PieChart(
              PieChartData(
                centerSpaceRadius: 42,
                sectionsSpace: 2,
                sections: [
                  for (final entry in entries)
                    PieChartSectionData(
                      value: entry.$2.toDouble(),
                      color: entry.$3,
                      radius: 34,
                      title: '${entry.$2}',
                      titleStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// 5. Daily task completion trend line chart (completion-date based).
class TaskCompletionTrendChart extends StatelessWidget {
  const TaskCompletionTrendChart({super.key, required this.points});

  final List<DailyTaskPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxCount = points.fold<int>(
      0,
      (prev, item) => math.max(prev, item.completedCount),
    );

    return ChartCard(
      title: 'Daily task completions',
      subtitle: 'Tasks completed each day (by completion date)',
      child: maxCount == 0
          ? const _ChartEmptyState('No completed tasks in this date range.')
          : LineChart(
              LineChartData(
                minY: 0,
                maxY: math.max(2, (maxCount + 1)).toDouble(),
                minX: 0,
                maxX: math.max(1, points.length - 1).toDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: math.max(1, (maxCount / 3).ceil()).toDouble(),
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: math.max(1, (maxCount / 3).ceil()).toDouble(),
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval:
                          math.max(1, (points.length / 5).ceil()).toDouble(),
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          _shortAxisDate(points[idx].date),
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                      final idx = spot.x.round().clamp(0, points.length - 1);
                      final point = points[idx];
                      return LineTooltipItem(
                        '${_shortAxisDate(point.date)}: '
                        '${point.completedCount} completed',
                        TextStyle(color: scheme.onSurface, fontSize: 11),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < points.length; i++)
                        FlSpot(
                          i.toDouble(),
                          points[i].completedCount.toDouble(),
                        ),
                    ],
                    isCurved: false,
                    color: scheme.primary,
                    barWidth: 2.3,
                    dotData: FlDotData(show: points.length <= 31),
                    belowBarData: BarAreaData(
                      show: true,
                      color: scheme.primary.withValues(alpha: 0.10),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// 6. Completed vs Pending/Open task comparison bar chart.
class TaskComparisonBarChart extends StatelessWidget {
  const TaskComparisonBarChart({super.key, required this.summary});

  final TaskAnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final openAssigned = summary.pendingInPeriod + summary.inProgressInPeriod;
    final maxVal = math.max(
      summary.completedAmongAssigned,
      math.max(openAssigned, summary.cancelledInPeriod),
    );

    final bars = <(String, int, Color)>[
      ('Completed', summary.completedAmongAssigned, semantic.success),
      ('Open', openAssigned, semantic.warning),
      ('Cancelled', summary.cancelledInPeriod, scheme.onSurfaceVariant),
    ];

    return ChartCard(
      title: 'Assigned task outcomes',
      subtitle: 'Completed vs open (pending/in-progress) vs cancelled',
      height: 170,
      child: maxVal == 0
          ? const _ChartEmptyState('No tasks assigned in this date range.')
          : BarChart(
              BarChartData(
                maxY: math.max(2, maxVal + 1).toDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: math.max(1, (maxVal / 3).ceil()).toDouble(),
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= bars.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            bars[idx].$1,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                      '${bars[group.x].$1}: ${rod.toY.toInt()}',
                      TextStyle(color: scheme.onSurface, fontSize: 11),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < bars.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: bars[i].$2.toDouble(),
                          width: 28,
                          color: bars[i].$3,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }
}

/// 7. Task priority distribution donut chart.
class TaskPriorityPieChart extends StatelessWidget {
  const TaskPriorityPieChart({super.key, required this.priorityCounts});

  final Map<TaskPriority, int> priorityCounts;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final entries = <(String, int, Color)>[
      ('Urgent', priorityCounts[TaskPriority.urgent] ?? 0, semantic.error),
      ('High', priorityCounts[TaskPriority.high] ?? 0, semantic.warning),
      ('Medium', priorityCounts[TaskPriority.medium] ?? 0, scheme.primary),
      ('Low', priorityCounts[TaskPriority.low] ?? 0, scheme.onSurfaceVariant),
    ].where((e) => e.$2 > 0).toList();

    return ChartCard(
      title: 'Task priority distribution',
      subtitle: 'Non-cancelled tasks assigned in this range',
      height: 170,
      legend: _LegendRow([
        for (final entry in entries) (entry.$3, '${entry.$1} (${entry.$2})'),
      ]),
      child: entries.isEmpty
          ? const _ChartEmptyState('No non-cancelled assigned tasks.')
          : PieChart(
              PieChartData(
                centerSpaceRadius: 42,
                sectionsSpace: 2,
                sections: [
                  for (final entry in entries)
                    PieChartSectionData(
                      value: entry.$2.toDouble(),
                      color: entry.$3,
                      radius: 34,
                      title: '${entry.$2}',
                      titleStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// 8. Tasks completed by category bar chart.
class TaskCategoryBarChart extends StatelessWidget {
  const TaskCategoryBarChart({super.key, required this.completedByCategory});

  final Map<String, int> completedByCategory;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = completedByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(6).toList();
    final maxVal = top.fold<int>(0, (prev, e) => math.max(prev, e.value));

    return ChartCard(
      title: 'Completed tasks by category',
      subtitle: 'Grouped by task category (completion date in range)',
      height: 170,
      child: top.isEmpty
          ? const _ChartEmptyState('No completed tasks in this date range.')
          : BarChart(
              BarChartData(
                maxY: math.max(2, maxVal + 1).toDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: math.max(1, (maxVal / 3).ceil()).toDouble(),
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= top.length) {
                          return const SizedBox.shrink();
                        }
                        final label = top[idx].key;
                        final short = label.length > 7
                            ? '${label.substring(0, 6)}…'
                            : label;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            short,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                      '${top[group.x].key}: ${rod.toY.toInt()}',
                      TextStyle(color: scheme.onSurface, fontSize: 11),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < top.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: top[i].value.toDouble(),
                          width: 20,
                          color: scheme.primary,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }
}

/// 9. Estimated task workload bar chart (daily or weekly buckets).
class TaskWorkloadBarChart extends StatelessWidget {
  const TaskWorkloadBarChart({super.key, required this.points});

  final List<DailyTaskPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final useWeekly = points.length > 35;
    final buckets = _bucketWorkload(points, weekly: useWeekly);
    final maxMinutes = buckets.fold<int>(
      0,
      (prev, item) => math.max(prev, item.$2),
    );

    return ChartCard(
      title: 'Estimated task workload',
      subtitle: useWeekly
          ? 'Estimated minutes assigned per week (not actual time)'
          : 'Estimated minutes assigned per day (not actual time)',
      child: maxMinutes == 0
          ? const _ChartEmptyState('No task duration estimates in this range.')
          : BarChart(
              BarChartData(
                maxY: math.max(15, (maxMinutes * 1.2)).ceilToDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}m',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval:
                          math.max(1, (buckets.length / 5).ceil()).toDouble(),
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= buckets.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          buckets[idx].$1,
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                      '${buckets[group.x].$1}: '
                      '${DateFormatting.formatMinutesCompact(buckets[group.x].$2)} est.',
                      TextStyle(color: scheme.onSurface, fontSize: 11),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < buckets.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: buckets[i].$2.toDouble(),
                          width: buckets.length > 20 ? 6 : 12,
                          color: scheme.tertiary.withValues(alpha: 0.85),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  List<(String, int)> _bucketWorkload(
    List<DailyTaskPoint> source, {
    required bool weekly,
  }) {
    if (!weekly) {
      return [
        for (final p in source) (_shortAxisDate(p.date), p.estimatedMinutes),
      ];
    }
    final result = <(String, int)>[];
    for (var i = 0; i < source.length; i += 7) {
      final chunk = source.sublist(i, math.min(i + 7, source.length));
      final sum = chunk.fold<int>(0, (acc, p) => acc + p.estimatedMinutes);
      result.add((_shortAxisDate(chunk.first.date), sum));
    }
    return result;
  }
}

/// 10. Focus timer minutes bar chart (strictly completed focus sessions).
class FocusTimeBarChart extends StatelessWidget {
  const FocusTimeBarChart({super.key, required this.points});

  final List<DailyFocusPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final useWeekly = points.length > 35;
    final buckets = _bucketFocus(points, weekly: useWeekly);
    final maxMinutes = buckets.fold<int>(
      0,
      (prev, item) => math.max(prev, item.$2),
    );

    return ChartCard(
      title: 'Focus timer trend',
      subtitle: useWeekly
          ? 'Completed focus minutes per week (separate from manual logs)'
          : 'Completed focus minutes per day (separate from manual logs)',
      child: maxMinutes == 0
          ? const _ChartEmptyState('No completed focus sessions in this range.')
          : BarChart(
              BarChartData(
                maxY: math.max(15, (maxMinutes * 1.2)).ceilToDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}m',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval:
                          math.max(1, (buckets.length / 5).ceil()).toDouble(),
                      getTitlesWidget: (v, _) {
                        final idx = v.round();
                        if (idx < 0 || idx >= buckets.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          buckets[idx].$1,
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surfaceContainerHigh,
                    getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                      '${buckets[group.x].$1}: '
                      '${DateFormatting.formatMinutesCompact(buckets[group.x].$2)} focused',
                      TextStyle(color: scheme.onSurface, fontSize: 11),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < buckets.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: buckets[i].$2.toDouble(),
                          width: buckets.length > 20 ? 6 : 12,
                          color: scheme.primary,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  List<(String, int)> _bucketFocus(
    List<DailyFocusPoint> source, {
    required bool weekly,
  }) {
    if (!weekly) {
      return [
        for (final p in source) (_shortAxisDate(p.date), p.focusedMinutes),
      ];
    }
    final result = <(String, int)>[];
    for (var i = 0; i < source.length; i += 7) {
      final chunk = source.sublist(i, math.min(i + 7, source.length));
      final sum = chunk.fold<int>(0, (acc, p) => acc + p.focusedMinutes);
      result.add((_shortAxisDate(chunk.first.date), sum));
    }
    return result;
  }
}
