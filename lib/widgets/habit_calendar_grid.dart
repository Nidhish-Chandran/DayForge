import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_analytics.dart';
import '../models/habit_models.dart';
import '../theme/app_theme.dart';

/// Compact month calendar displaying a habit's occurrence history using
/// DayForge semantic colors for completed, partial, skipped, missed, paused,
/// and pending days.
class HabitCalendarGrid extends StatefulWidget {
  const HabitCalendarGrid({
    super.key,
    required this.habit,
    required this.occurrencesByDate,
    required this.pauseWindows,
    required this.today,
    this.onDateTap,
  });

  final HabitDefinition habit;
  final Map<String, HabitOccurrenceRecord> occurrencesByDate;
  final List<HabitPauseWindow> pauseWindows;
  final DateTime today;
  final ValueChanged<DateTime>? onDateTap;

  @override
  State<HabitCalendarGrid> createState() => _HabitCalendarGridState();
}

class _HabitCalendarGridState extends State<HabitCalendarGrid> {
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    _visibleMonth = DateTime(widget.today.year, widget.today.month, 1);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth =
          DateTime(_visibleMonth.year, _visibleMonth.month + delta, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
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
    final todayIso = DateFormatting.toIsoDate(widget.today);

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => _shiftMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                  tooltip: 'Previous month',
                  visualDensity: VisualDensity.compact,
                ),
                Expanded(
                  child: Text(
                    DateFormatting.formatMonthYear(_visibleMonth),
                    textAlign: TextAlign.center,
                    style: textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  onPressed: () => _shiftMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                  tooltip: 'Next month',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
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
                final record = widget.occurrencesByDate[iso];
                final isPaused = HabitScheduleEngine.isPausedOnDate(
                  widget.pauseWindows,
                  cellDate,
                );
                final isWithinPeriod = HabitScheduleEngine.isWithinActivePeriod(
                  widget.habit,
                  cellDate,
                );
                final matchesFreq = HabitScheduleEngine.matchesFrequency(
                  widget.habit,
                  cellDate,
                );
                final isToday = iso == todayIso;
                final isPast = DateFormatting.isBeforeDay(
                  cellDate,
                  widget.today,
                );
                final isScheduled = isWithinPeriod && matchesFreq && !isPaused;
                final canTap = widget.onDateTap != null &&
                    isWithinPeriod &&
                    !DateFormatting.isAfterDay(cellDate, widget.today);

                final (bg, fg, border) = _resolveCellColors(
                  scheme: colorScheme,
                  semantic: semantic,
                  record: record,
                  isPaused: isPaused && isWithinPeriod && matchesFreq,
                  isScheduled: isScheduled,
                  isToday: isToday,
                  isPast: isPast,
                );

                return InkWell(
                  onTap: canTap ? () => widget.onDateTap!(cellDate) : null,
                  borderRadius: AppRadii.badge,
                  child: Container(
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: AppRadii.badge,
                      border: Border.all(
                        color: border,
                        width: isToday ? 1.8 : 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '$dayNumber',
                        style: textTheme.labelMedium?.copyWith(
                          color: fg,
                          fontWeight: isToday || record != null
                              ? FontWeight.w600
                              : FontWeight.w400,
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
              alignment: WrapAlignment.center,
              children: [
                _LegendDot(color: semantic.success, label: 'Completed'),
                _LegendDot(color: semantic.warning, label: 'Partial'),
                _LegendDot(
                  color: colorScheme.onSurfaceVariant,
                  label: 'Skipped',
                ),
                _LegendDot(color: semantic.error, label: 'Missed'),
                _LegendDot(color: semantic.border, label: 'Paused / Off'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  (Color, Color, Color) _resolveCellColors({
    required ColorScheme scheme,
    required DayForgeSemanticColors semantic,
    required HabitOccurrenceRecord? record,
    required bool isPaused,
    required bool isScheduled,
    required bool isToday,
    required bool isPast,
  }) {
    if (record != null) {
      switch (record.status) {
        case HabitOccurrenceStatus.completed:
          return (
            semantic.successContainer,
            semantic.success,
            isToday ? semantic.success : semantic.success.withValues(alpha: 0.4),
          );
        case HabitOccurrenceStatus.partial:
          return (
            semantic.warningContainer,
            semantic.warning,
            isToday ? semantic.warning : semantic.warning.withValues(alpha: 0.4),
          );
        case HabitOccurrenceStatus.skipped:
          return (
            scheme.surfaceContainerHigh,
            scheme.onSurfaceVariant,
            isToday ? scheme.primary : semantic.border,
          );
        case HabitOccurrenceStatus.missed:
          return (
            semantic.errorContainer,
            semantic.error,
            semantic.error.withValues(alpha: 0.4),
          );
        case HabitOccurrenceStatus.pending:
          if (isPast && !isPaused) {
            return (
              semantic.errorContainer,
              semantic.error,
              semantic.error.withValues(alpha: 0.4),
            );
          }
          break;
      }
    }

    if (isPaused) {
      return (
        scheme.surfaceContainerLow,
        scheme.onSurfaceVariant.withValues(alpha: 0.55),
        semantic.borderSubtle,
      );
    }

    if (isScheduled && isPast) {
      return (
        semantic.errorContainer,
        semantic.error,
        semantic.error.withValues(alpha: 0.35),
      );
    }

    if (isScheduled && isToday) {
      return (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        scheme.primary,
      );
    }

    if (isScheduled) {
      return (
        scheme.surfaceContainer,
        scheme.onSurface,
        semantic.borderSubtle,
      );
    }

    return (
      Colors.transparent,
      scheme.onSurfaceVariant.withValues(alpha: 0.4),
      Colors.transparent,
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.xxs),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
