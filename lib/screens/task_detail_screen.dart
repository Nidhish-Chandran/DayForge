import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/task_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/grouped_card.dart';
import '../widgets/inline_banner.dart';
import '../widgets/section_header.dart';
import 'task_form_screen.dart';

/// Redesigned detail view for a single one-time task with inline overdue notice,
/// status/priority selectors, grouped metadata, and subtask progress checklist.
class TaskDetailScreen extends ConsumerStatefulWidget {
  const TaskDetailScreen({super.key, required this.taskId});

  final int taskId;

  @override
  ConsumerState<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<TaskDetailScreen> {
  final _subtaskController = TextEditingController();

  @override
  void dispose() {
    _subtaskController.dispose();
    super.dispose();
  }

  Future<void> _addSubtask() async {
    final title = _subtaskController.text.trim();
    if (title.isEmpty) return;
    await ref.read(taskControllerProvider).addSubtask(widget.taskId, title);
    _subtaskController.clear();
  }

  Future<void> _reschedule(TaskItem task) async {
    final initial = DateFormatting.parseIsoDate(task.scheduledDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    await ref.read(taskControllerProvider).rescheduleTask(
      taskId: task.id,
      newDate: picked,
    );
  }

  Future<void> _confirmDelete(TaskItem task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text(
          task.subtasks.isEmpty
              ? 'This permanently removes "${task.title}" from your device.'
              : 'This permanently removes "${task.title}" and its '
                    '${task.subtasks.length} subtask(s) from your device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await ref.read(taskControllerProvider).deleteTask(task.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final taskAsync = ref.watch(taskDetailProvider(widget.taskId));
    final today = ref.watch(currentDateProvider);

    return taskAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Task details')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Task details')),
        body: Padding(
          padding: AppSpacing.pagePadding,
          child: InlineBanner(
            message: 'Unable to load task: $error',
            tone: InlineBannerTone.error,
          ),
        ),
      ),
      data: (task) {
        if (task == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Task details')),
            body: const Center(child: Text('Task no longer exists.')),
          );
        }

        final semantic = context.semanticColors;
        final textTheme = Theme.of(context).textTheme;
        final isOverdue = task.isOverdueOn(today);
        final controller = ref.read(taskControllerProvider);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Task details'),
            actions: [
              IconButton(
                tooltip: 'Edit task',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TaskFormScreen(existing: task),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Reschedule',
                icon: const Icon(Icons.event_repeat_rounded),
                onPressed: () => _reschedule(task),
              ),
              IconButton(
                tooltip: 'Delete task',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: semantic.error,
                ),
                onPressed: () => _confirmDelete(task),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              children: [
                Text(task.title, style: textTheme.headlineSmall),
                if (task.description.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(task.description, style: textTheme.bodyMedium),
                ],
                if (isOverdue) ...[
                  const SizedBox(height: AppSpacing.sm),
                  const InlineBanner(
                    message:
                        'This task is overdue. Complete or reschedule it.',
                    tone: InlineBannerTone.error,
                    icon: Icons.warning_amber_rounded,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Status'),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final status in TaskStatus.values)
                      ChoiceChip(
                        label: Text(status.label),
                        selected: task.status == status,
                        onSelected: (_) =>
                            controller.setStatus(task.id, status),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Priority'),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final priority in TaskPriority.values)
                      ChoiceChip(
                        label: Text(priority.label),
                        selected: task.priority == priority,
                        onSelected: (_) =>
                            controller.changePriority(task.id, priority),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Details & dates'),
                const SizedBox(height: AppSpacing.xs),
                GroupedCard(
                  children: [
                    _DetailRow(
                      icon: Icons.event_rounded,
                      label: 'Assigned date',
                      value: DateFormatting.formatShortDate(
                        DateFormatting.parseIsoDate(task.scheduledDate),
                      ),
                    ),
                    if (task.formattedDeadline != null)
                      _DetailRow(
                        icon: Icons.schedule_rounded,
                        label: 'Deadline',
                        value: task.formattedDeadline!,
                      ),
                    _DetailRow(
                      icon: Icons.timer_outlined,
                      label: 'Estimated duration',
                      value: task.estimatedDurationMinutes != null &&
                              task.estimatedDurationMinutes! > 0
                          ? DateFormatting.formatMinutesCompact(
                              task.estimatedDurationMinutes!,
                            )
                          : 'Not set',
                    ),
                    if (task.categoryName != null)
                      _DetailRow(
                        icon: Icons.label_outline_rounded,
                        label: 'Category',
                        value: task.categoryName!,
                      ),
                    if (task.completedAt != null)
                      _DetailRow(
                        icon: Icons.check_circle_outline_rounded,
                        label: 'Completed on',
                        value: DateFormatting.formatShortDate(task.completedAt!),
                      ),
                    _DetailRow(
                      icon: Icons.calendar_today_rounded,
                      label: 'Created',
                      value: DateFormatting.formatShortDate(task.createdAt),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(
                  title: task.subtasks.isEmpty
                      ? 'Subtasks'
                      : 'Subtasks (${task.completedSubtaskCount}/${task.subtasks.length})',
                ),
                if (task.subtasks.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    child: LinearProgressIndicator(
                      value: task.completedSubtaskCount / task.subtasks.length,
                      minHeight: 5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        task.completedSubtaskCount == task.subtasks.length
                            ? semantic.success
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subtaskController,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addSubtask(),
                        decoration: const InputDecoration(
                          labelText: 'Add subtask',
                          hintText: 'Break into a smaller step',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    IconButton.filledTonal(
                      onPressed: _addSubtask,
                      icon: const Icon(Icons.add_rounded),
                      tooltip: 'Add subtask',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (task.subtasks.isEmpty)
                  Card(
                    child: Padding(
                      padding: AppSpacing.cardPadding,
                      child: Text(
                        'No subtasks yet. Break this task into smaller steps.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  )
                else
                  GroupedCard(
                    children: [
                      for (final subtask in task.subtasks)
                        CheckboxListTile(
                          value: subtask.isCompleted,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            subtask.title,
                            style: TextStyle(
                              decoration: subtask.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          secondary: IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: AppIconSizes.md,
                            ),
                            tooltip: 'Delete subtask',
                            onPressed: () =>
                                controller.deleteSubtask(subtask.id),
                          ),
                          onChanged: (checked) => controller.toggleSubtask(
                            subtask.id,
                            checked ?? false,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: AppIconSizes.sm,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(label, style: textTheme.bodySmall),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              value,
              style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
