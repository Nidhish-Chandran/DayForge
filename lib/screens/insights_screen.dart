import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/analytics_models.dart';
import '../models/dashboard_summary.dart';
import '../providers/analytics_provider.dart';
import '../providers/dashboard_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/activity_heatmap.dart';
import '../widgets/app_pill.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/grouped_card.dart';
import '../widgets/insights_charts.dart';
import '../widgets/section_header.dart';
import '../widgets/summary_metric_card.dart';

/// Redesigned Insights & Analytics dashboard with clear hierarchy and
/// progressive disclosure for secondary breakdown charts.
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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xxs,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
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
                    const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${activePreset.title} • ${activeRange.displayLabel}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            snapshotAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.xxl),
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
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    final trendColor = switch (comparison.direction) {
      TrendDirection.improving => semantic.success,
      TrendDirection.declining => semantic.error,
      TrendDirection.stable => scheme.onSurfaceVariant,
      TrendDirection.insufficientData => scheme.onSurfaceVariant,
    };
    final trendBg = switch (comparison.direction) {
      TrendDirection.improving => semantic.successContainer,
      TrendDirection.declining => semantic.errorContainer,
      _ => scheme.surfaceContainer,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Combined overview
        const SectionHeader(title: 'Combined overview'),
        const SizedBox(height: AppSpacing.xs),
        _MetricGrid(
          tiles: [
            SummaryMetricCard(
              label: 'Overall productivity',
              value: _pct(combined.overallProductivityPercent),
              subtitle: comparison.direction.label,
              accent: trendColor,
            ),
            SummaryMetricCard(
              label: 'Weekly habit rate',
              value: _pct(combined.weeklyHabitConsistencyPercent),
              subtitle: 'Last 7 days',
            ),
            SummaryMetricCard(
              label: 'Today completed',
              value:
                  '${combined.habitsCompletedToday}/${combined.habitsScheduledToday}H • '
                  '${combined.tasksCompletedToday}/${combined.tasksScheduledToday}T',
              subtitle: 'Habits • Tasks',
            ),
            SummaryMetricCard(
              label: 'Time (actual / est.)',
              value:
                  '${DateFormatting.formatMinutesCompact(combined.totalActualHabitMinutes)} / '
                  '${DateFormatting.formatMinutesCompact(combined.totalEstimatedTaskMinutes)}',
              subtitle: 'Habits • Tasks',
            ),
          ],
        ),
        if (comparison.hasPreviousData && comparison.deltaPoints != null) ...[
          const SizedBox(height: AppSpacing.xs),
          AppPill(
            label:
                '${comparison.deltaPoints! >= 0 ? '+' : ''}${comparison.deltaPoints!.round()} pts vs prior ${snapshot.range.dayCount}d',
            foreground: trendColor,
            background: trendBg,
          ),
        ],
        const SizedBox(height: AppSpacing.xl),

        // 2. Observations
        const SectionHeader(title: 'Your Insights'),
        const SizedBox(height: AppSpacing.xs),
        GroupedCard(
          children: [
            for (final observation in snapshot.observations)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_graph_rounded,
                      size: AppIconSizes.sm,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        observation.text,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),

        // 3. Habit analytics
        const SectionHeader(title: 'Habit analytics'),
        const SizedBox(height: AppSpacing.xs),
        _MetricGrid(
          tiles: [
            SummaryMetricCard(
              label: 'Habit completion',
              value: _pct(habit.completionPercent),
              subtitle:
                  '${habit.completed}/${habit.applicableDenominator} applicable',
              accent: scheme.primary,
            ),
            SummaryMetricCard(
              label: 'Streaks (cur / best)',
              value: '${habit.bestCurrentStreak} / ${habit.bestEverStreak}',
              subtitle: 'Scheduled days',
            ),
            SummaryMetricCard(
              label: 'Actual habit time',
              value: DateFormatting.formatMinutesCompact(
                habit.totalActualMinutes,
              ),
              subtitle:
                  'Avg ${habit.averageMinutesPerScheduledDay.round()}m / day',
            ),
            SummaryMetricCard(
              label: 'Scheduled / Missed',
              value: '${habit.totalScheduled} / ${habit.missed}',
              subtitle: '${habit.partial} partial • ${habit.skipped} skipped',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        HabitCompletionTrendChart(points: habit.dailyPoints),
        const SizedBox(height: AppSpacing.xs),
        Card(
          child: ExpansionTile(
            title: Text(
              'More habit charts (3)',
              style: textTheme.titleSmall,
            ),
            subtitle: Text(
              'Consistency comparison, time logged, and status split',
              style: textTheme.bodySmall,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  0,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: [
                    HabitConsistencyBarChart(items: habit.habitBreakdown),
                    const SizedBox(height: AppSpacing.sm),
                    HabitTimeBarChart(points: habit.dailyPoints),
                    const SizedBox(height: AppSpacing.sm),
                    HabitStatusPieChart(summary: habit),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (habit.habitBreakdown.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          GroupedCard(
            children: [
              for (final item in habit.habitBreakdown)
                ListTile(
                  dense: true,
                  title: Text(item.title),
                  subtitle: Text(
                    '${item.completed} done • ${item.partial} partial • '
                    '${item.missed} missed • Streak ${item.currentStreak} '
                    '(best ${item.bestStreak})',
                  ),
                  trailing: Text(
                    _pct(item.completionPercent),
                    style: textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xl),

        // 4. Task analytics
        const SectionHeader(title: 'Task analytics'),
        const SizedBox(height: AppSpacing.xs),
        _MetricGrid(
          tiles: [
            SummaryMetricCard(
              label: 'Task completion',
              value: _pct(task.completionPercent),
              subtitle:
                  '${task.completedAmongAssigned}/${task.assignedInPeriod} assigned',
              accent: semantic.success,
            ),
            SummaryMetricCard(
              label: 'Created / Completed',
              value: '${task.createdInPeriod} / ${task.completedInPeriod}',
              subtitle: 'By created / done date',
            ),
            SummaryMetricCard(
              label: 'Estimated workload',
              value: DateFormatting.formatMinutesCompact(
                task.totalEstimatedMinutes,
              ),
              subtitle:
                  'Avg ${task.averageEstimatedMinutes.round()}m per task',
            ),
            SummaryMetricCard(
              label: 'Overdue open tasks',
              value: '${task.overdueCount}',
              subtitle:
                  '${task.pendingInPeriod} pend. • ${task.inProgressInPeriod} prog.',
              accent: task.overdueCount > 0 ? semantic.error : null,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        TaskCompletionTrendChart(points: task.dailyPoints),
        const SizedBox(height: AppSpacing.xs),
        Card(
          child: ExpansionTile(
            title: Text('More task charts (4)', style: textTheme.titleSmall),
            subtitle: Text(
              'Outcomes, priority split, categories, and estimated workload',
              style: textTheme.bodySmall,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  0,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: [
                    TaskComparisonBarChart(summary: task),
                    const SizedBox(height: AppSpacing.sm),
                    TaskPriorityPieChart(priorityCounts: task.priorityCounts),
                    const SizedBox(height: AppSpacing.sm),
                    TaskCategoryBarChart(
                      completedByCategory: task.completedByCategory,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TaskWorkloadBarChart(points: task.dailyPoints),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        // 5. Focus timer analytics
        const SectionHeader(title: 'Focus timer analytics'),
        const SizedBox(height: AppSpacing.xs),
        _MetricGrid(
          tiles: [
            SummaryMetricCard(
              label: 'Total focused time',
              value: DateFormatting.formatMinutesCompact(
                snapshot.focusSummary.totalFocusedMinutes,
              ),
              subtitle: 'Completed focus only',
              accent: scheme.primary,
            ),
            SummaryMetricCard(
              label: 'Completed sessions',
              value: '${snapshot.focusSummary.completedSessionCount}',
              subtitle: 'Excl. breaks & cancelled',
            ),
            SummaryMetricCard(
              label: 'Average session',
              value:
                  '${snapshot.focusSummary.averageSessionMinutes.round()}m',
              subtitle: 'Per completed focus',
            ),
            const SummaryMetricCard(
              label: 'Counting rule',
              value: 'Separate',
              subtitle: 'No double-counting',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        FocusTimeBarChart(points: snapshot.focusSummary.dailyPoints),
        if (snapshot.focusSummary.minutesByHabit.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          GroupedCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xxs,
                ),
                child: Text('Focus time by habit', style: textTheme.titleSmall),
              ),
              for (final entry in snapshot.focusSummary.minutesByHabit.entries)
                ListTile(
                  dense: true,
                  title: Text(entry.key),
                  trailing:
                      Text(DateFormatting.formatMinutesCompact(entry.value)),
                ),
            ],
          ),
        ],
        if (snapshot.focusSummary.minutesByTask.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          GroupedCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xxs,
                ),
                child: Text('Focus time by task', style: textTheme.titleSmall),
              ),
              for (final entry in snapshot.focusSummary.minutesByTask.entries)
                ListTile(
                  dense: true,
                  title: Text(entry.key),
                  trailing:
                      Text(DateFormatting.formatMinutesCompact(entry.value)),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xl),

        // 6. 12-month activity heatmap
        const SectionHeader(title: '12-month activity'),
        const SizedBox(height: AppSpacing.xs),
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

  final List<SummaryMetricCard> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 330) {
          return Column(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1) const SizedBox(height: AppSpacing.xs),
              ],
            ],
          );
        }
        return GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.xs,
          crossAxisSpacing: AppSpacing.xs,
          childAspectRatio: 1.55,
          children: tiles,
        );
      },
    );
  }
}
