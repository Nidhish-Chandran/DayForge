import 'package:material_ui/material_ui.dart';

import '../models/analytics_models.dart';
import '../models/dashboard_summary.dart';
import '../theme/app_theme.dart';

/// 12-month calendar-style activity heatmap with month navigation and
/// tap-to-inspect daily details. Uses DayForge semantic colors to distinguish
/// unscheduled days from scheduled-but-incomplete days.
class ActivityHeatmapCard extends StatefulWidget {
  const ActivityHeatmapCard({
    super.key,
    required this.heatmapByDate,
    required this.today,
  });

  final Map<String, HeatmapDayActivity> heatmapByDate;
  final DateTime today;

  @override
  State<ActivityHeatmapCard> createState() => _ActivityHeatmapCardState();
}

class _ActivityHeatmapCardState extends State<ActivityHeatmapCard> {
  late DateTime _visibleMonth;
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _visibleMonth = DateTime(widget.today.year, widget.today.month, 1);
    _selectedDate = widget.today;
  }

  DateTime get _earliestMonth {
    final earliestDay = DateFormatting.addDays(widget.today, -364);
    return DateTime(earliestDay.year, earliestDay.month, 1);
  }

  DateTime get _latestMonth =>
      DateTime(widget.today.year, widget.today.month, 1);

  void _shiftMonth(int delta) {
    final candidate =
        DateTime(_visibleMonth.year, _visibleMonth.month + delta, 1);
    if (candidate.isBefore(_earliestMonth) ||
        candidate.isAfter(_latestMonth)) {
      return;
    }
    setState(() => _visibleMonth = candidate);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    final firstDay = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    final leadingBlanks = firstDay.weekday - DateTime.monday;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    final canGoBack = _visibleMonth.isAfter(_earliestMonth);
    final canGoForward = _visibleMonth.isBefore(_latestMonth);

    final selectedActivity = _selectedDate != null
        ? widget.heatmapByDate[DateFormatting.toIsoDate(_selectedDate!)]
        : null;

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Activity heatmap', style: textTheme.titleSmall),
                      Text(
                        'Last 12 months • Tap any date to inspect',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: canGoBack ? () => _shiftMonth(-1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  visualDensity: VisualDensity.compact,
                ),
                Text(
                  DateFormatting.formatMonthYear(_visibleMonth),
                  style: textTheme.labelMedium,
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: canGoForward ? () => _shiftMonth(1) : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: Center(
                      child: Text(label, style: textTheme.labelSmall),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: totalCells,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 5,
                crossAxisSpacing: 5,
              ),
              itemBuilder: (context, index) {
                final dayNumber = index - leadingBlanks + 1;
                if (dayNumber < 1 || dayNumber > daysInMonth) {
                  return const SizedBox.shrink();
                }

                final cellDate = DateTime(
                  _visibleMonth.year,
                  _visibleMonth.month,
                  dayNumber,
                );
                final iso = DateFormatting.toIsoDate(cellDate);
                final activity = widget.heatmapByDate[iso];
                final isSelected = _selectedDate != null &&
                    DateFormatting.isSameDay(cellDate, _selectedDate!);
                final isFuture = DateFormatting.isAfterDay(
                  cellDate,
                  widget.today,
                );

                final (fill, border, textColor) = _cellStyle(
                  scheme: scheme,
                  semantic: semantic,
                  activity: activity,
                  isSelected: isSelected,
                  isFuture: isFuture,
                );

                return InkWell(
                  onTap: activity == null
                      ? null
                      : () => setState(() => _selectedDate = cellDate),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: border,
                        width: isSelected ? 1.8 : 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '$dayNumber',
                        style: textTheme.labelSmall?.copyWith(
                          color: textColor,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xxs,
              children: [
                _LegendBox(
                  color: scheme.surfaceContainerLow,
                  border: semantic.borderSubtle,
                  label: 'No activity',
                ),
                _LegendBox(
                  color: semantic.errorContainer,
                  border: semantic.error.withValues(alpha: 0.4),
                  label: 'Incomplete',
                ),
                _LegendBox(
                  color: scheme.primary.withValues(alpha: 0.25),
                  label: 'Low',
                ),
                _LegendBox(
                  color: scheme.primary.withValues(alpha: 0.55),
                  label: 'Medium',
                ),
                _LegendBox(color: scheme.primary, label: 'High'),
              ],
            ),
            if (selectedActivity != null) ...[
              const SizedBox(height: AppSpacing.sm),
              const Divider(),
              const SizedBox(height: AppSpacing.xs),
              Text(
                DateFormatting.formatShortDate(selectedActivity.date),
                style: textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xxs),
              if (!selectedActivity.hasScheduledActivity &&
                  selectedActivity.completedTasks == 0)
                Text(
                  'No scheduled habits or completed tasks on this date.',
                  style: textTheme.bodySmall,
                )
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    Text(
                      'Completed habits: ${selectedActivity.completedHabits}',
                      style: textTheme.bodySmall,
                    ),
                    Text(
                      'Partial: ${selectedActivity.partialHabits}',
                      style: textTheme.bodySmall,
                    ),
                    Text(
                      'Missed: ${selectedActivity.missedHabits}',
                      style: textTheme.bodySmall,
                    ),
                    Text(
                      'Completed tasks: ${selectedActivity.completedTasks}',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  (Color, Color, Color) _cellStyle({
    required ColorScheme scheme,
    required DayForgeSemanticColors semantic,
    required HeatmapDayActivity? activity,
    required bool isSelected,
    required bool isFuture,
  }) {
    if (isFuture || activity == null) {
      return (
        Colors.transparent,
        Colors.transparent,
        scheme.onSurfaceVariant.withValues(alpha: 0.35),
      );
    }

    if (activity.intensityLevel > 0) {
      final alpha = switch (activity.intensityLevel) {
        1 => 0.25,
        2 => 0.48,
        3 => 0.74,
        _ => 0.96,
      };
      return (
        scheme.primary.withValues(alpha: alpha),
        isSelected ? scheme.onSurface : scheme.primary.withValues(alpha: 0.4),
        activity.intensityLevel >= 3 ? scheme.onPrimary : scheme.onSurface,
      );
    }

    if (activity.hasScheduledButIncomplete) {
      return (
        semantic.errorContainer,
        isSelected ? scheme.onSurface : semantic.error.withValues(alpha: 0.4),
        semantic.error,
      );
    }

    return (
      scheme.surfaceContainerLow,
      isSelected ? scheme.primary : semantic.borderSubtle,
      scheme.onSurfaceVariant,
    );
  }
}

class _LegendBox extends StatelessWidget {
  const _LegendBox({
    required this.color,
    required this.label,
    this.border,
  });

  final Color color;
  final Color? border;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: border != null ? Border.all(color: border!) : null,
          ),
        ),
        const SizedBox(width: AppSpacing.xxs),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
