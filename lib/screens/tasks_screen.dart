import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/task_providers.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/section_header.dart';
import '../widgets/task_card.dart';
import 'task_detail_screen.dart';
import 'task_form_screen.dart';

/// Complete Daily Task Management screen with date navigation, status filters,
/// overdue/today/upcoming/completed sections, and prominent Add Task action.
class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(currentDateProvider);
    final selectedDate = ref.watch(taskSelectedDateProvider);
    final activeFilter = ref.watch(taskFilterProvider);
    final boardAsync = ref.watch(taskBoardProvider);
    final board = boardAsync.value;
    final isToday = DateFormatting.isSameDay(selectedDate, today);

    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TaskFormScreen(initialDate: selectedDate),
            ),
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add task'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous day',
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () =>
                          ref.read(taskSelectedDateProvider.notifier).shiftDays(-1),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickDate(context, ref, selectedDate),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              Text(
                                isToday
                                    ? 'Today'
                                    : DateFormatting.formatShortDate(
                                        selectedDate,
                                      ),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              if (isToday)
                                Text(
                                  DateFormatting.formatShortDate(selectedDate),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (!isToday)
                      TextButton(
                        onPressed: () => ref
                            .read(taskSelectedDateProvider.notifier)
                            .jumpToToday(),
                        child: const Text('Today'),
                      ),
                    IconButton(
                      tooltip: 'Next day',
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () =>
                          ref.read(taskSelectedDateProvider.notifier).shiftDays(1),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final filter in TaskFilter.values)
                  ChoiceChip(
                    label: Text(filter.label),
                    selected: activeFilter == filter,
                    onSelected: (_) =>
                        ref.read(taskFilterProvider.notifier).select(filter),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (boardAsync.isLoading && board == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (board == null || board.isEmpty)
              EmptyStateView(
                icon: Icons.task_alt_rounded,
                title: _emptyTitle(activeFilter),
                description:
                    'One-time tasks hold a date, optional deadline, priority, '
                    'estimated duration, and subtasks. They never repeat '
                    'automatically.',
              )
            else ...[
              if (board.overdueTasks.isNotEmpty) ...[
                SectionHeader(
                  title: 'Overdue (${board.overdueTasks.length})',
                ),
                const SizedBox(height: 8),
                for (final task in board.overdueTasks) ...[
                  _buildCard(context, ref, task, today),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 12),
              ],
              SectionHeader(
                title: isToday
                    ? "Today's tasks (${board.dateTasks.length})"
                    : '${DateFormatting.formatShortDate(selectedDate)} (${board.dateTasks.length})',
              ),
              const SizedBox(height: 8),
              if (board.dateTasks.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      isToday
                          ? 'No tasks scheduled for today.'
                          : 'No tasks scheduled for this date.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                )
              else
                for (final task in board.dateTasks) ...[
                  _buildCard(context, ref, task, today),
                  const SizedBox(height: 10),
                ],
              if (board.upcomingTasks.isNotEmpty) ...[
                const SizedBox(height: 16),
                SectionHeader(
                  title: 'Upcoming (${board.upcomingTasks.length})',
                ),
                const SizedBox(height: 8),
                for (final task in board.upcomingTasks) ...[
                  _buildCard(context, ref, task, today),
                  const SizedBox(height: 10),
                ],
              ],
              if (board.completedTasks.isNotEmpty &&
                  activeFilter != TaskFilter.pending &&
                  activeFilter != TaskFilter.inProgress &&
                  activeFilter != TaskFilter.cancelled) ...[
                const SizedBox(height: 16),
                SectionHeader(
                  title: 'Completed (${board.completedTasks.length})',
                ),
                const SizedBox(height: 8),
                for (final task in board.completedTasks) ...[
                  _buildCard(context, ref, task, today),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    WidgetRef ref,
    TaskItem task,
    DateTime today,
  ) {
    final controller = ref.read(taskControllerProvider);
    return TaskCard(
      task: task,
      today: today,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TaskDetailScreen(taskId: task.id),
          ),
        );
      },
      onToggleComplete: () {
        if (task.status == TaskStatus.completed) {
          controller.reopenTask(task.id);
        } else {
          controller.completeTask(task.id);
        }
      },
      onReschedule: task.isOverdueOn(today)
          ? () => _rescheduleTask(context, ref, task)
          : null,
    );
  }

  Future<void> _pickDate(
    BuildContext context,
    WidgetRef ref,
    DateTime current,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      ref.read(taskSelectedDateProvider.notifier).selectDate(picked);
    }
  }

  Future<void> _rescheduleTask(
    BuildContext context,
    WidgetRef ref,
    TaskItem task,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: ref.read(currentDateProvider),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    await ref.read(taskControllerProvider).rescheduleTask(
      taskId: task.id,
      newDate: picked,
    );
  }

  String _emptyTitle(TaskFilter filter) {
    return switch (filter) {
      TaskFilter.all => 'No tasks yet',
      TaskFilter.pending => 'No pending tasks',
      TaskFilter.inProgress => 'No tasks in progress',
      TaskFilter.completed => 'No completed tasks yet',
      TaskFilter.cancelled => 'No cancelled tasks',
    };
  }
}
