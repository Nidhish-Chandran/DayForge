import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../theme/app_theme.dart';
import 'app_pill.dart';

/// Habit row / card displaying title, schedule/target metadata, calm neutral
/// category label, completion status, and optional partial progress bar.
///
/// Set [embedded] to `true` when rendering inside a [GroupedCard] so borders
/// and elevations are not duplicated.
class HabitCard extends StatelessWidget {
  const HabitCard({
    super.key,
    required this.entry,
    required this.showCompletionControl,
    required this.onTap,
    this.onStatusTap,
    this.embedded = false,
    this.currentStreak,
  });

  final ScheduledHabitEntry entry;
  final bool showCompletionControl;
  final VoidCallback onTap;
  final VoidCallback? onStatusTap;
  final bool embedded;
  final int? currentStreak;

  @override
  Widget build(BuildContext context) {
    final habit = entry.habit;
    final status = entry.status;
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    final (statusFg, statusBg, statusIcon) = _statusStyle(
      status: status,
      colorScheme: colorScheme,
      semantic: semantic,
    );
    final durationLabel = _durationSummary(
      status: status,
      actualMinutes: entry.actualMinutes,
      targetMinutes: habit.targetDurationMinutes,
    );
    final showProgress =
        showCompletionControl && status == HabitOccurrenceStatus.partial;

    final content = InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (showCompletionControl)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: Semantics(
                      button: true,
                      label:
                          'Update status for ${habit.title} (${status.label})',
                      child: InkResponse(
                        onTap: onStatusTap,
                        radius: 22,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: status == HabitOccurrenceStatus.pending
                                ? Colors.transparent
                                : statusBg,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: status == HabitOccurrenceStatus.pending
                                  ? semantic.border
                                  : statusFg,
                              width: 1.6,
                            ),
                          ),
                          child: status == HabitOccurrenceStatus.pending
                              ? null
                              : Icon(
                                  statusIcon,
                                  size: AppIconSizes.xs,
                                  color: statusFg,
                                ),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                      ),
                      child: Icon(
                        habit.isArchived
                            ? Icons.archive_outlined
                            : habit.isPaused
                            ? Icons.pause_circle_outline_rounded
                            : Icons.repeat_rounded,
                        size: AppIconSizes.sm,
                        color: habit.isPaused
                            ? semantic.warning
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              habit.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall?.copyWith(
                                decoration: showCompletionControl &&
                                        status ==
                                            HabitOccurrenceStatus.completed
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: habit.isArchived ||
                                        (showCompletionControl &&
                                            (status ==
                                                    HabitOccurrenceStatus
                                                        .completed ||
                                                status ==
                                                    HabitOccurrenceStatus
                                                        .skipped))
                                    ? colorScheme.onSurfaceVariant
                                    : colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (showCompletionControl &&
                              status != HabitOccurrenceStatus.pending) ...[
                            const SizedBox(width: AppSpacing.xs),
                            AppPill(
                              label: status.label,
                              foreground: statusFg,
                              background: statusBg,
                            ),
                          ] else if (!showCompletionControl &&
                              habit.isArchived) ...[
                            const SizedBox(width: AppSpacing.xs),
                            AppPill.neutral(context: context, label: 'Archived'),
                          ] else if (!showCompletionControl &&
                              habit.isPaused) ...[
                            const SizedBox(width: AppSpacing.xs),
                            AppPill(
                              label: 'Paused',
                              foreground: semantic.warning,
                              background: semantic.warningContainer,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(habit.frequencyLabel, style: textTheme.bodySmall),
                          if (durationLabel != null)
                            Text('• $durationLabel', style: textTheme.bodySmall),
                          if (habit.categoryName != null)
                            AppPill.neutral(
                              context: context,
                              label: habit.categoryName!,
                            ),
                          if (currentStreak != null && currentStreak! > 0)
                            AppPill(
                              label: '${currentStreak}d',
                              icon: Icons.local_fire_department_rounded,
                              foreground: colorScheme.primary,
                              background: colorScheme.primaryContainer,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Icon(
                  Icons.chevron_right_rounded,
                  size: AppIconSizes.sm,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            if (showProgress) ...[
              const SizedBox(height: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(left: 42),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  child: LinearProgressIndicator(
                    value: entry.progress,
                    minHeight: 5,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(statusFg),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (embedded) return content;
    return Card(clipBehavior: Clip.antiAlias, child: content);
  }

  String? _durationSummary({
    required HabitOccurrenceStatus status,
    required int actualMinutes,
    required int? targetMinutes,
  }) {
    if (showCompletionControl &&
        (status == HabitOccurrenceStatus.partial ||
            (status == HabitOccurrenceStatus.completed && actualMinutes > 0))) {
      if (targetMinutes != null && targetMinutes > 0) {
        return '${DateFormatting.formatMinutesCompact(actualMinutes)} / '
            '${DateFormatting.formatMinutesCompact(targetMinutes)}';
      }
      return '${DateFormatting.formatMinutesCompact(actualMinutes)} logged';
    }
    if (targetMinutes != null && targetMinutes > 0) {
      return '${DateFormatting.formatMinutesCompact(targetMinutes)} target';
    }
    return null;
  }

  (Color, Color, IconData) _statusStyle({
    required HabitOccurrenceStatus status,
    required ColorScheme colorScheme,
    required DayForgeSemanticColors semantic,
  }) {
    return switch (status) {
      HabitOccurrenceStatus.completed => (
        semantic.success,
        semantic.successContainer,
        Icons.check_rounded,
      ),
      HabitOccurrenceStatus.partial => (
        semantic.warning,
        semantic.warningContainer,
        Icons.timelapse_rounded,
      ),
      HabitOccurrenceStatus.skipped => (
        colorScheme.onSurfaceVariant,
        colorScheme.surfaceContainerHigh,
        Icons.remove_rounded,
      ),
      HabitOccurrenceStatus.missed => (
        semantic.error,
        semantic.errorContainer,
        Icons.close_rounded,
      ),
      HabitOccurrenceStatus.pending => (
        semantic.border,
        Colors.transparent,
        Icons.circle_outlined,
      ),
    };
  }
}
