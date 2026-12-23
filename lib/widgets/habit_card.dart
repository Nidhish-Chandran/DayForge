import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';

/// Compact card displaying a habit, its schedule/category metadata, target vs
/// actual duration, progress bar, and quick status button.
class HabitCard extends StatelessWidget {
  const HabitCard({
    super.key,
    required this.entry,
    required this.showCompletionControl,
    required this.onTap,
    this.onStatusTap,
  });

  final ScheduledHabitEntry entry;
  final bool showCompletionControl;
  final VoidCallback onTap;
  final VoidCallback? onStatusTap;

  @override
  Widget build(BuildContext context) {
    final habit = entry.habit;
    final status = entry.status;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final statusColor = _statusColor(status, colorScheme);
    final statusIcon = _statusIcon(status);
    final targetMinutes = habit.targetDurationMinutes;
    final durationLabel = _durationSummary(
      status: status,
      actualMinutes: entry.actualMinutes,
      targetMinutes: targetMinutes,
    );

    final showProgress =
        status == HabitOccurrenceStatus.partial ||
        status == HabitOccurrenceStatus.completed;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showCompletionControl)
                    Padding(
                      padding: const EdgeInsets.only(right: 10, top: 1),
                      child: InkWell(
                        onTap: onStatusTap,
                        borderRadius: BorderRadius.circular(20),
                        child: Tooltip(
                          message: 'Update status (${status.label})',
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: status == HabitOccurrenceStatus.pending
                                  ? Colors.transparent
                                  : statusColor.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: statusColor,
                                width: status == HabitOccurrenceStatus.pending
                                    ? 1.5
                                    : 1.2,
                              ),
                            ),
                            child: Icon(
                              statusIcon,
                              size: 18,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(right: 10, top: 2),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          habit.isArchived
                              ? Icons.archive_outlined
                              : habit.isPaused
                              ? Icons.pause_circle_outline_rounded
                              : Icons.repeat_rounded,
                          size: 18,
                          color: colorScheme.onSurfaceVariant,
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
                                style: textTheme.titleSmall?.copyWith(
                                  decoration:
                                      showCompletionControl &&
                                              status ==
                                                  HabitOccurrenceStatus
                                                      .completed
                                          ? TextDecoration.lineThrough
                                          : null,
                                  color: habit.isArchived
                                      ? colorScheme.onSurfaceVariant
                                      : colorScheme.onSurface,
                                ),
                              ),
                            ),
                            if (showCompletionControl)
                              _CompactPill(
                                label: status.label,
                                foreground: statusColor,
                                background: statusColor.withValues(alpha: 0.12),
                              )
                            else if (habit.isArchived)
                              _CompactPill(
                                label: 'Archived',
                                foreground: colorScheme.onSurfaceVariant,
                                background: colorScheme.surfaceContainerHigh,
                              )
                            else if (habit.isPaused)
                              _CompactPill(
                                label: 'Paused',
                                foreground: colorScheme.tertiary,
                                background: colorScheme.tertiary.withValues(
                                  alpha: 0.14,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              habit.frequencyLabel,
                              style: textTheme.bodySmall,
                            ),
                            if (durationLabel != null)
                              Text(
                                '• $durationLabel',
                                style: textTheme.bodySmall,
                              ),
                            if (habit.categoryName != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer
                                      .withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  habit.categoryName!,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (showCompletionControl && showProgress) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: entry.progress,
                    minHeight: 5,
                    backgroundColor: colorScheme.surfaceContainerHigh,
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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

  Color _statusColor(HabitOccurrenceStatus status, ColorScheme scheme) {
    return switch (status) {
      HabitOccurrenceStatus.completed => scheme.primary,
      HabitOccurrenceStatus.partial => scheme.tertiary,
      HabitOccurrenceStatus.skipped => scheme.onSurfaceVariant,
      HabitOccurrenceStatus.missed => scheme.error,
      HabitOccurrenceStatus.pending => scheme.outline,
    };
  }

  IconData _statusIcon(HabitOccurrenceStatus status) {
    return switch (status) {
      HabitOccurrenceStatus.completed => Icons.check_rounded,
      HabitOccurrenceStatus.partial => Icons.timelapse_rounded,
      HabitOccurrenceStatus.skipped => Icons.skip_next_rounded,
      HabitOccurrenceStatus.missed => Icons.close_rounded,
      HabitOccurrenceStatus.pending => Icons.circle_outlined,
    };
  }
}

class _CompactPill extends StatelessWidget {
  const _CompactPill({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
