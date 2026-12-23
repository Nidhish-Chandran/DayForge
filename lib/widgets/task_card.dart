import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/task_models.dart';

/// Compact card displaying a one-time task, its priority, status control,
/// category, estimated duration, deadline, and subtask count.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.today,
    required this.onTap,
    required this.onToggleComplete,
    this.onReschedule,
  });

  final TaskItem task;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onToggleComplete;
  final VoidCallback? onReschedule;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isOverdue = task.isOverdueOn(today);
    final isCompleted = task.status == TaskStatus.completed;
    final isCancelled = task.status == TaskStatus.cancelled;

    final priorityColor = _priorityColor(task.priority, colorScheme);
    final statusColor = _statusColor(task.status, colorScheme);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 10, top: 1),
                child: InkWell(
                  onTap: onToggleComplete,
                  borderRadius: BorderRadius.circular(20),
                  child: Tooltip(
                    message: isCompleted ? 'Reopen task' : 'Complete task',
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isCompleted
                            ? colorScheme.primary.withValues(alpha: 0.16)
                            : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCompleted ? colorScheme.primary : statusColor,
                          width: isCompleted ? 1.4 : 1.5,
                        ),
                      ),
                      child: Icon(
                        isCompleted
                            ? Icons.check_rounded
                            : isCancelled
                            ? Icons.block_rounded
                            : task.status == TaskStatus.inProgress
                            ? Icons.play_arrow_rounded
                            : Icons.circle_outlined,
                        size: 16,
                        color: isCompleted ? colorScheme.primary : statusColor,
                      ),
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
                        const SizedBox(width: 8),
                        _Badge(
                          label: task.priority.label,
                          foreground: priorityColor,
                          background: priorityColor.withValues(alpha: 0.12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          DateFormatting.formatShortDate(
                            DateFormatting.parseIsoDate(task.scheduledDate),
                          ),
                          style: textTheme.bodySmall?.copyWith(
                            color: isOverdue
                                ? colorScheme.error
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
                          _Badge(
                            label: task.categoryName!,
                            foreground: colorScheme.onPrimaryContainer,
                            background: colorScheme.primaryContainer.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        if (task.status == TaskStatus.inProgress)
                          _Badge(
                            label: 'In Progress',
                            foreground: colorScheme.primary,
                            background: colorScheme.primary.withValues(
                              alpha: 0.12,
                            ),
                          ),
                        if (task.status == TaskStatus.cancelled)
                          _Badge(
                            label: 'Cancelled',
                            foreground: colorScheme.onSurfaceVariant,
                            background: colorScheme.surfaceContainerHigh,
                          ),
                      ],
                    ),
                    if (task.formattedDeadline != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: isOverdue
                                ? colorScheme.error
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Due ${task.formattedDeadline}',
                            style: textTheme.labelSmall?.copyWith(
                              color: isOverdue
                                  ? colorScheme.error
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (isOverdue && onReschedule != null) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: onReschedule,
                          icon: const Icon(Icons.event_repeat_rounded, size: 15),
                          label: const Text('Reschedule'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _priorityColor(TaskPriority priority, ColorScheme scheme) {
    return switch (priority) {
      TaskPriority.low => scheme.onSurfaceVariant,
      TaskPriority.medium => scheme.primary,
      TaskPriority.high => scheme.tertiary,
      TaskPriority.urgent => scheme.error,
    };
  }

  Color _statusColor(TaskStatus status, ColorScheme scheme) {
    return switch (status) {
      TaskStatus.pending => scheme.outline,
      TaskStatus.inProgress => scheme.primary,
      TaskStatus.completed => scheme.primary,
      TaskStatus.cancelled => scheme.onSurfaceVariant,
    };
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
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
