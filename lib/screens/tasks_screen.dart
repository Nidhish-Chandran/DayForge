import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/task_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_pill.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/grouped_card.dart';
import '../widgets/section_header.dart';
import '../widgets/task_card.dart';
import 'task_detail_screen.dart';
import 'task_form_screen.dart';

enum _TaskSortMode {
  defaultOrder('Default'),
  priority('Priority'),
  duration('Estimate');

  const _TaskSortMode(this.label);
  final String label;
}

/// Redesigned Daily Task workspace with date switcher, status filters, sorting,
/// compact daily workload summary, and grouped one-time task lists.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  _TaskSortMode _sortMode = _TaskSortMode.defaultOrder;

  List<TaskItem> _sortTasks(List<TaskItem> source) {
    if (_sortMode == _TaskSortMode.defaultOrder) return source;
    final copy = List<TaskItem>.from(source);
    switch (_sortMode) {
      case _TaskSortMode.priority:
        copy.sort((a, b) => b.priority.index.compareTo(a.priority.index));
      case _TaskSortMode.duration:
        copy.sort(
          (a, b) => (b.estimatedDurationMinutes ?? 0).compareTo(
            a.estimatedDurationMinutes ?? 0,
          ),
        );
      case _TaskSortMode.defaultOrder:
        break;
    }
    return copy;
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(currentDateProvider);
    final selectedDate = ref.watch(taskSelectedDateProvider);
    final activeFilter = ref.watch(taskFilterProvider);
    final boardAsync = ref.watch(taskBoardProvider);
    final overview =
        ref.watch(taskOverviewProvider).value ?? TaskOverview.empty;
    final board = boardAsync.value;
    final isToday = DateFormatting.isSameDay(selectedDate, today);

    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          PopupMenuButton<_TaskSortMode>(
            tooltip: 'Sort tasks',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sortMode,
            onSelected: (mode) => setState(() => _sortMode = mode),
            itemBuilder: (_) => [
              for (final mode in _TaskSortMode.values)
                PopupMenuItem(
                  value: mode,
                  child: Row(
                    children: [
                      if (_sortMode == mode)
                        Icon(
                          Icons.check_rounded,
                          size: AppIconSizes.xs,
                          color: colorScheme.primary,
                        )
                      else
                        const SizedBox(width: AppIconSizes.xs),
                      const SizedBox(width: AppSpacing.xs),
                      Text(mode.label),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, selectedDate),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add task'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xxs,
            AppSpacing.md,
            96,
          ),
          children: [
            // Date navigator bar
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xxs,
                  vertical: AppSpacing.xxs,
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous day',
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => ref
                          .read(taskSelectedDateProvider.notifier)
                          .shiftDays(-1),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickDate(context, ref, selectedDate),
                        borderRadius: AppRadii.badge,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xs,
                          ),
                          child: Column(
                            children: [
                              Text(
                                isToday
                                    ? 'Today'
                                    : DateFormatting.formatShortDate(
                                        selectedDate,
                                      ),
                                style: textTheme.titleSmall,
                              ),
                              if (isToday)
                                Text(
                                  DateFormatting.formatShortDate(selectedDate),
                                  style: textTheme.bodySmall,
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
                      onPressed: () => ref
                          .read(taskSelectedDateProvider.notifier)
                          .shiftDays(1),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Compact overview metadata strip (today only)
            if (isToday &&
                (overview.scheduledToday > 0 || overview.overdueCount > 0)) ...[
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppPill.neutral(
                    context: context,
                    label: '${overview.pendingToday} open',
                  ),
                  if (overview.completedToday > 0)
                    AppPill(
                      label: '${overview.completedToday} done',
                      foreground: semantic.success,
                      background: semantic.successContainer,
                    ),
                  if (overview.overdueCount > 0)
                    AppPill(
                      label: '${overview.overdueCount} overdue',
                      foreground: semantic.error,
                      background: semantic.errorContainer,
                    ),
                  if (overview.totalEstimatedMinutesToday > 0)
                    AppPill.neutral(
                      context: context,
                      label:
                          '${DateFormatting.formatMinutesCompact(overview.totalEstimatedMinutesToday)} est.',
                      icon: Icons.timer_outlined,
                    ),
                  if (_sortMode != _TaskSortMode.defaultOrder)
                    AppPill(
                      label: 'Sort: ${_sortMode.label}',
                      foreground: colorScheme.primary,
                      background: colorScheme.primaryContainer,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            // Status filter strip
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in TaskFilter.values) ...[
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: activeFilter == filter,
                      onSelected: (_) =>
                          ref.read(taskFilterProvider.notifier).select(filter),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            if (boardAsync.isLoading && board == null)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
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
                actionLabel: activeFilter == TaskFilter.all
                    ? 'Create first task'
                    : null,
                onAction: activeFilter == TaskFilter.all
                    ? () => _openForm(context, selectedDate)
                    : null,
              )
            else ...[
              if (board.overdueTasks.isNotEmpty) ...[
                SectionHeader(
                  title: 'Overdue (${board.overdueTasks.length})',
                ),
                const SizedBox(height: AppSpacing.xs),
                GroupedCard(
                  children: [
                    for (final task in _sortTasks(board.overdueTasks))
                      _buildRow(context, ref, task, today),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
              SectionHeader(
                title: isToday
                    ? "Today's tasks (${board.dateTasks.length})"
                    : '${DateFormatting.formatShortDate(selectedDate)} (${board.dateTasks.length})',
              ),
              const SizedBox(height: AppSpacing.xs),
              if (board.dateTasks.isEmpty)
                Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      isToday
                          ? 'No tasks scheduled for today.'
                          : 'No tasks scheduled for this date.',
                      style: textTheme.bodySmall,
                    ),
                  ),
                )
              else
                GroupedCard(
                  children: [
                    for (final task in _sortTasks(board.dateTasks))
                      _buildRow(context, ref, task, today),
                  ],
                ),
              if (board.upcomingTasks.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(
                  title: 'Upcoming (${board.upcomingTasks.length})',
                ),
                const SizedBox(height: AppSpacing.xs),
                GroupedCard(
                  children: [
                    for (final task in _sortTasks(board.upcomingTasks))
                      _buildRow(context, ref, task, today),
                  ],
                ),
              ],
              if (board.completedTasks.isNotEmpty &&
                  activeFilter != TaskFilter.pending &&
                  activeFilter != TaskFilter.inProgress &&
                  activeFilter != TaskFilter.cancelled) ...[
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(
                  title: 'Completed (${board.completedTasks.length})',
                ),
                const SizedBox(height: AppSpacing.xs),
                GroupedCard(
                  children: [
                    for (final task in board.completedTasks)
                      _buildRow(context, ref, task, today),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  void _openForm(BuildContext context, DateTime selectedDate) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TaskFormScreen(initialDate: selectedDate),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    WidgetRef ref,
    TaskItem task,
    DateTime today,
  ) {
    final controller = ref.read(taskControllerProvider);
    return TaskCard(
      task: task,
      today: today,
      embedded: true,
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
