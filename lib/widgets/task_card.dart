import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/task_models.dart';
import '../theme/app_theme.dart';
import 'app_pill.dart';

/// Task row / card displaying a one-time task with a rounded-square checkbox
/// (visually distinct from Habits' circular rings), selective priority badge,
/// category, estimated duration, deadline, and subtask progress.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.today,
    required this.onTap,
    required this.onToggleComplete,
    this.onReschedule,
    this.embedded = false,
  });

  final TaskItem task;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onToggleComplete;
  final VoidCallback? onReschedule;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final isOverdue = task.isOverdueOn(today);
    final isCompleted = task.status == TaskStatus.completed;
    final isCancelled = task.status == TaskStatus.cancelled;

    final (priorityFg, priorityBg) = _priorityStyle(
      task.priority,
      colorScheme,
      semantic,
    );
    final showPriority = !isCompleted &&
        !isCancelled &&
        (task.priority == TaskPriority.urgent ||
            task.priority == TaskPriority.high ||
            task.priority == TaskPriority.medium);

    final boxBorderColor = isCompleted
        ? semantic.success
        : isOverdue
        ? semantic.error
        : task.status == TaskStatus.inProgress
        ? colorScheme.primary
        : semantic.border;

    final content = InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm, top: 2),
              child: Semantics(
                button: true,
                label: isCompleted
                    ? 'Reopen ${task.title}'
                    : 'Complete ${task.title}',
                child: InkResponse(
                  onTap: onToggleComplete,
                  radius: 20,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? semantic.successContainer
                          : task.status == TaskStatus.inProgress
                          ? colorScheme.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadii.xs),
                      border: Border.all(color: boxBorderColor, width: 1.6),
                    ),
                    child: isCompleted
                        ? Icon(
                            Icons.check_rounded,
                            size: AppIconSizes.xs,
                            color: semantic.success,
                          )
                        : isCancelled
                        ? Icon(
                            Icons.block_rounded,
                            size: 14,
                            color: colorScheme.onSurfaceVariant,
                          )
                        : task.status == TaskStatus.inProgress
                        ? Icon(
                            Icons.play_arrow_rounded,
                            size: AppIconSizes.xs,
                            color: colorScheme.primary,
                          )
                        : null,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          style: textTheme.titleSmall?.copyWith(
                            decoration: isCompleted || isCancelled
                                ? TextDecoration.lineThrough
                                : null,
                            color: isCompleted || isCancelled
                                ? colorScheme.onSurfaceVariant
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (showPriority) ...[
                        const SizedBox(width: AppSpacing.xs),
                        AppPill(
                          label: task.priority.label,
                          foreground: priorityFg,
                          background: priorityBg,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        DateFormatting.formatShortDate(
                          DateFormatting.parseIsoDate(task.scheduledDate),
                        ),
                        style: textTheme.bodySmall?.copyWith(
                          color: isOverdue
                              ? semantic.error
                              : colorScheme.onSurfaceVariant,
                          fontWeight:
                              isOverdue ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                      if (task.estimatedDurationMinutes != null &&
                          task.estimatedDurationMinutes! > 0)
                        Text(
                          '• ${DateFormatting.formatMinutesCompact(task.estimatedDurationMinutes!)} est.',
                          style: textTheme.bodySmall,
                        ),
                      if (task.subtasks.isNotEmpty)
                        Text(
                          '• ${task.completedSubtaskCount}/${task.subtasks.length} subtasks',
                          style: textTheme.bodySmall,
                        ),
                      if (task.categoryName != null)
                        AppPill.neutral(
                          context: context,
                          label: task.categoryName!,
                        ),
                      if (task.status == TaskStatus.inProgress)
                        AppPill(
                          label: 'In Progress',
                          foreground: colorScheme.primary,
                          background: colorScheme.primaryContainer,
                        ),
                      if (task.status == TaskStatus.cancelled)
                        AppPill.neutral(context: context, label: 'Cancelled'),
                    ],
                  ),
                  if (task.formattedDeadline != null) ...[
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: isOverdue
                              ? semantic.error
                              : colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Expanded(
                          child: Text(
                            'Due ${task.formattedDeadline}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: isOverdue
                                  ? semantic.error
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (isOverdue && onReschedule != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    TextButton.icon(
                      onPressed: onReschedule,
                      icon: const Icon(
                        Icons.event_repeat_rounded,
                        size: AppIconSizes.xs,
                      ),
                      label: const Text('Reschedule'),
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxs,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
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
      ),
    );

    if (embedded) return content;
    return Card(clipBehavior: Clip.antiAlias, child: content);
  }

  (Color, Color) _priorityStyle(
    TaskPriority priority,
    ColorScheme scheme,
    DayForgeSemanticColors semantic,
  ) {
    return switch (priority) {
      TaskPriority.urgent => (semantic.error, semantic.errorContainer),
      TaskPriority.high => (semantic.warning, semantic.warningContainer),
      TaskPriority.medium => (
        scheme.onSurfaceVariant,
        scheme.surfaceContainer,
      ),
      TaskPriority.low => (scheme.onSurfaceVariant, scheme.surfaceContainer),
    };
  }
}
