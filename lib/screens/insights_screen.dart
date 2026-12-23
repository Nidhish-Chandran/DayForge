import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/analytics_models.dart';
import '../models/dashboard_summary.dart';
import '../providers/analytics_provider.dart';
import '../providers/dashboard_provider.dart';
import '../widgets/activity_heatmap.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/insights_charts.dart';
import '../widgets/section_header.dart';

/// Data-driven Insights & Analytics dashboard powered by real Drift records
/// and `fl_chart`.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activePreset = ref.watch(analyticsRangePresetProvider);
    final activeRange = ref.watch(analyticsDateRangeProvider);
    final snapshotAsync = ref.watch(insightsSnapshotProvider);
    final today = ref.watch(currentDateProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final preset in AnalyticsRangePreset.values) ...[
                    ChoiceChip(
                      label: Text(preset.label),
                      selected: activePreset == preset,
                      onSelected: (_) async {
                        if (preset == AnalyticsRangePreset.custom) {
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2020),
                            lastDate: today,
                            initialDateRange: DateTimeRange(
                              start: activeRange.start,
                              end: DateFormatting.isAfterDay(
                                activeRange.end,
                                today,
                              )
                                  ? today
                                  : activeRange.end,
                            ),
                          );
                          if (picked != null) {
                            ref
                                .read(analyticsCustomRangeProvider.notifier)
                                .setRange(
                                  AnalyticsDateRange(
                                    start: picked.start,
                                    end: picked.end,
                                  ),
                                );
                            ref
                                .read(analyticsRangePresetProvider.notifier)
                                .select(AnalyticsRangePreset.custom);
                          }
                        } else {
                          ref
                              .read(analyticsRangePresetProvider.notifier)
                              .select(preset);
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${activePreset.title} • ${activeRange.displayLabel}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            snapshotAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => EmptyStateView(
                icon: Icons.error_outline_rounded,
                title: 'Unable to calculate insights',
                description: error.toString(),
              ),
              data: (snapshot) => _InsightsContent(snapshot: snapshot),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightsContent extends StatelessWidget {
  const _InsightsContent({required this.snapshot});

  final InsightsSnapshot snapshot;

  String _pct(double? value) => value == null ? '—' : '${value.round()}%';

  @override
  Widget build(BuildContext context) {
    final habit = snapshot.habitSummary;
    final task = snapshot.taskSummary;
    final combined = snapshot.combinedOverview;
    final comparison = combined.periodComparison;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Combined overview'),
        const SizedBox(height: 8),
        _MetricGrid(
          tiles: [
            _KpiTile(
              label: 'Overall productivity',
              value: _pct(combined.overallProductivityPercent),
              subtitle: comparison.direction.label,
              accent: switch (comparison.direction) {
                TrendDirection.improving => scheme.primary,
                TrendDirection.declining => scheme.error,
                TrendDirection.stable => scheme.onSurfaceVariant,
                TrendDirection.insufficientData => scheme.onSurfaceVariant,
              },
            ),
            _KpiTile(
              label: 'Weekly habit rate',
              value: _pct(combined.weeklyHabitConsistencyPercent),
              subtitle: 'Last 7 days',
            ),
            _KpiTile(
              label: 'Today completed',
              value:
                  '${combined.habitsCompletedToday}/${combined.habitsScheduledToday} H • '
                  '${combined.tasksCompletedToday}/${combined.tasksScheduledToday} T',
              subtitle: 'Habits • Tasks',
            ),
            _KpiTile(
              label: 'Time (actual / est.)',
              value:
                  '${DateFormatting.formatMinutesCompact(combined.totalActualHabitMinutes)} / '
                  '${DateFormatting.formatMinutesCompact(combined.totalEstimatedTaskMinutes)}',
              subtitle: 'Habits • Tasks',
            ),
          ],
        ),
        if (comparison.hasPreviousData && comparison.deltaPoints != null) ...[
          const SizedBox(height: 8),
          Text(
            'Compared to previous ${snapshot.range.dayCount}-day period: '
            '${comparison.deltaPoints! >= 0 ? '+' : ''}'
            '${comparison.deltaPoints!.round()} pts '
            '(${comparison.direction.label})',
            style: textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 22),
        const SectionHeader(title: 'Your Insights'),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < snapshot.observations.length; i++) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.auto_graph_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          snapshot.observations[i].text,
                          style: textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  if (i < snapshot.observations.length - 1)
                    const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader(title: 'Habit analytics'),
        const SizedBox(height: 8),
        _MetricGrid(
          tiles: [
            _KpiTile(
              label: 'Habit completion',
              value: _pct(habit.completionPercent),
              subtitle: '${habit.completed}/${habit.applicableDenominator} applicable',
              accent: scheme.primary,
            ),
            _KpiTile(
              label: 'Streaks (cur / best)',
              value: '${habit.bestCurrentStreak} / ${habit.bestEverStreak}',
              subtitle: 'Scheduled days',
            ),
            _KpiTile(
              label: 'Actual habit time',
              value: DateFormatting.formatMinutesCompact(
                habit.totalActualMinutes,
              ),
              subtitle:
                  'Avg ${habit.averageMinutesPerScheduledDay.round()}m / scheduled day',
            ),
            _KpiTile(
              label: 'Scheduled / Missed',
              value: '${habit.totalScheduled} / ${habit.missed}',
              subtitle:
                  '${habit.partial} partial • ${habit.skipped} skipped',
            ),
          ],
        ),
        if (habit.mostConsistentHabit != null) ...[
          const SizedBox(height: 10),
          Card(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Most consistent: ${habit.mostConsistentHabit!.title} '
                    '(${_pct(habit.mostConsistentHabit!.completionPercent)})',
                    style: textTheme.bodySmall,
                  ),
                  if (habit.leastConsistentHabit != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Least consistent: ${habit.leastConsistentHabit!.title} '
                      '(${_pct(habit.leastConsistentHabit!.completionPercent)})',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        HabitCompletionTrendChart(points: habit.dailyPoints),
        const SizedBox(height: 12),
        HabitConsistencyBarChart(items: habit.habitBreakdown),
        const SizedBox(height: 12),
        HabitTimeBarChart(points: habit.dailyPoints),
        const SizedBox(height: 12),
        HabitStatusPieChart(summary: habit),
        if (habit.habitBreakdown.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < habit.habitBreakdown.length; i++) ...[
                  ListTile(
                    dense: true,
                    title: Text(habit.habitBreakdown[i].title),
                    subtitle: Text(
                      '${habit.habitBreakdown[i].completed} done • '
                      '${habit.habitBreakdown[i].partial} partial • '
                      '${habit.habitBreakdown[i].missed} missed • '
                      'Streak ${habit.habitBreakdown[i].currentStreak} '
                      '(best ${habit.habitBreakdown[i].bestStreak})',
                    ),
                    trailing: Text(
                      _pct(habit.habitBreakdown[i].completionPercent),
                      style: textTheme.titleSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  if (i < habit.habitBreakdown.length - 1) const Divider(),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        const SectionHeader(title: 'Task analytics'),
        const SizedBox(height: 8),
        _MetricGrid(
          tiles: [
            _KpiTile(
              label: 'Task completion',
              value: _pct(task.completionPercent),
              subtitle:
                  '${task.completedAmongAssigned}/${task.assignedInPeriod} assigned (excl. cancelled)',
              accent: scheme.primary,
            ),
            _KpiTile(
              label: 'Created / Completed',
              value: '${task.createdInPeriod} / ${task.completedInPeriod}',
              subtitle: 'By created / done date',
            ),
            _KpiTile(
              label: 'Estimated workload',
              value: DateFormatting.formatMinutesCompact(
                task.totalEstimatedMinutes,
              ),
              subtitle:
                  'Avg ${task.averageEstimatedMinutes.round()}m per estimated task',
            ),
            _KpiTile(
              label: 'Overdue open tasks',
              value: '${task.overdueCount}',
              subtitle:
                  '${task.pendingInPeriod} pend. • ${task.inProgressInPeriod} prog. • ${task.cancelledInPeriod} canc.',
              accent: task.overdueCount > 0 ? scheme.error : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        TaskCompletionTrendChart(points: task.dailyPoints),
        const SizedBox(height: 12),
        TaskComparisonBarChart(summary: task),
        const SizedBox(height: 12),
        TaskPriorityPieChart(priorityCounts: task.priorityCounts),
        const SizedBox(height: 12),
        TaskCategoryBarChart(completedByCategory: task.completedByCategory),
        const SizedBox(height: 12),
        TaskWorkloadBarChart(points: task.dailyPoints),
        const SizedBox(height: 24),
        const SectionHeader(title: 'Focus timer analytics'),
        const SizedBox(height: 8),
        _MetricGrid(
          tiles: [
            _KpiTile(
              label: 'Total focused time',
              value: DateFormatting.formatMinutesCompact(
                snapshot.focusSummary.totalFocusedMinutes,
              ),
              subtitle: 'Completed focus only',
              accent: scheme.primary,
            ),
            _KpiTile(
              label: 'Completed sessions',
              value: '${snapshot.focusSummary.completedSessionCount}',
              subtitle: 'Excl. breaks & cancelled',
            ),
            _KpiTile(
              label: 'Average session',
              value:
                  '${snapshot.focusSummary.averageSessionMinutes.round()}m',
              subtitle: 'Per completed focus',
            ),
            const _KpiTile(
              label: 'Counting rule',
              value: 'Separate',
              subtitle: 'No double-counting',
            ),
          ],
        ),
        const SizedBox(height: 12),
        FocusTimeBarChart(points: snapshot.focusSummary.dailyPoints),
        if (snapshot.focusSummary.minutesByHabit.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  child: Text('Focus time by habit', style: textTheme.titleSmall),
                ),
                for (final entry in snapshot.focusSummary.minutesByHabit.entries)
                  ListTile(
                    dense: true,
                    title: Text(entry.key),
                    trailing: Text(DateFormatting.formatMinutesCompact(entry.value)),
                  ),
              ],
            ),
          ),
        ],
        if (snapshot.focusSummary.minutesByTask.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  child: Text('Focus time by task', style: textTheme.titleSmall),
                ),
                for (final entry in snapshot.focusSummary.minutesByTask.entries)
                  ListTile(
                    dense: true,
                    title: Text(entry.key),
                    trailing: Text(DateFormatting.formatMinutesCompact(entry.value)),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        const SectionHeader(title: '12-month activity'),
        const SizedBox(height: 8),
        ActivityHeatmapCard(
          heatmapByDate: snapshot.heatmapByDate,
          today: snapshot.today,
        ),
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.tiles});

  final List<_KpiTile> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 330) {
          return Column(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }
        return GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: tiles,
        );
      },
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.subtitle,
    this.accent,
  });

  final String label;
  final String value;
  final String subtitle;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: textTheme.labelSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: textTheme.titleMedium?.copyWith(color: accent),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
