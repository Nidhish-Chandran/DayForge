import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_destination.dart';
import '../models/dashboard_summary.dart';
import '../models/focus_models.dart';
import '../models/habit_models.dart';
import '../models/task_models.dart';
import '../providers/analytics_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/diary_providers.dart';
import '../providers/focus_providers.dart';
import '../providers/habit_providers.dart';
import '../providers/navigation_provider.dart';
import '../providers/task_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_linear_bar.dart';
import '../widgets/animated_progress_ring.dart';
import '../widgets/app_pill.dart';
import '../widgets/dayforge_encouragement.dart';
import '../widgets/grouped_card.dart';
import '../widgets/inline_banner.dart';
import '../widgets/section_header.dart';
import 'diary_editor_screen.dart';
import 'diary_home_screen.dart';
import 'focus_timer_screen.dart';
import 'habit_detail_screen.dart';
import 'habit_form_screen.dart';
import 'task_detail_screen.dart';
import 'task_form_screen.dart';

/// Redesigned DayForge Home dashboard built on the centralized forge-amber
/// design system. Keeps recurring habits and one-time tasks strictly separate.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const int _maxPreviewItems = 4;

  static String _greetingForHour(int hour) {
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(currentDateProvider);
    final habitOverviewAsync = ref.watch(habitOverviewProvider);
    final taskOverviewAsync = ref.watch(taskOverviewProvider);
    final todayHabitsAsync = ref.watch(todayScheduledHabitsProvider);
    final taskBoardAsync = ref.watch(homeTaskBoardProvider);
    final recentSessions =
        ref.watch(recentFocusSessionsProvider).value ?? const [];
    final diaryEntries = ref.watch(diaryEntriesProvider).value ?? const [];
    final bestCurrentStreak =
        ref.watch(insightsSnapshotProvider).value?.habitSummary.bestCurrentStreak ??
        0;

    final habitOverview = habitOverviewAsync.value ?? HabitOverview.empty;
    final taskOverview = taskOverviewAsync.value ?? TaskOverview.empty;
    final todayHabits = todayHabitsAsync.value ?? const <ScheduledHabitEntry>[];
    final taskBoard = taskBoardAsync.value;

    final focusTodaySessions = recentSessions.where(
      (s) =>
          s.sessionType == FocusSessionType.focus &&
          s.status == FocusSessionStatus.completed &&
          DateFormatting.isSameDay(s.startTimestamp, today),
    );
    final focusTodayMinutes = focusTodaySessions.fold<int>(
      0,
      (sum, s) => sum + (s.actualFocusedSeconds / 60).round(),
    );
    final focusTodayCount = focusTodaySessions.length;
    final hasJournalToday = diaryEntries.any(
      (e) => DateFormatting.isSameDay(e.createdAt, today),
    );
    final encouragement = DayForgeEncouragement.dailySummary(
      completedItems:
          habitOverview.completedToday + taskOverview.completedToday,
      totalItems: habitOverview.scheduledToday + taskOverview.scheduledToday,
      hasFocusToday: focusTodayCount > 0,
      hasJournalToday: hasJournalToday,
    );

    final relevantTasks = _selectRelevantTasks(taskBoard, today);
    final totalRelevantTasks = relevantTasks.length;

    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final greeting = _greetingForHour(DateTime.now().hour);

    void openHabitsTab() =>
        ref.read(navigationProvider.notifier).select(AppDestination.habits);
    void openTasksTab() =>
        ref.read(navigationProvider.notifier).select(AppDestination.tasks);
    void openInsightsTab() =>
        ref.read(navigationProvider.notifier).select(AppDestination.insights);
    void openSettingsTab() =>
        ref.read(navigationProvider.notifier).select(AppDestination.settings);
    void openDiary() => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DiaryHomeScreen()),
    );
    void openFocus() => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const FocusTimerScreen()),
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                'assets/branding/dayforge_icon.png',
                width: 26,
                height: 26,
                errorBuilder: (_, _, _) => Icon(
                  Icons.local_fire_department_rounded,
                  size: AppIconSizes.md,
                  color: colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            const Text('DayForge'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'My Diary',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DiaryHomeScreen(),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: openSettingsTab,
          ),
          const SizedBox(width: AppSpacing.xxs),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: AppSpacing.pagePadding,
          children: [
            // 1. Friendly time-aware greeting, date & calm encouragement
            Text(greeting, style: textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              DateFormatting.formatHeaderDate(today),
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              encouragement,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 2. Unified daily progress card (animated ring + separate systems)
            const SectionHeader(title: 'Today at a glance'),
            const SizedBox(height: AppSpacing.xs),
            _DailyProgressCard(
              habitOverview: habitOverview,
              taskOverview: taskOverview,
              focusTodayMinutes: focusTodayMinutes,
              bestCurrentStreak: bestCurrentStreak,
              onHabitsTap: openHabitsTab,
              onTasksTap: openTasksTab,
            ),
            const SizedBox(height: AppSpacing.lg),

            // Quick module navigation strip (Today, Journal, Focus, Insights, You)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ModuleQuickChip(
                    icon: Icons.wb_sunny_outlined,
                    label: 'Today',
                    onTap: openHabitsTab,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _ModuleQuickChip(
                    icon: Icons.menu_book_outlined,
                    label: 'Journal',
                    onTap: openDiary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _ModuleQuickChip(
                    icon: Icons.timer_outlined,
                    label: 'Focus',
                    onTap: openFocus,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _ModuleQuickChip(
                    icon: Icons.bar_chart_rounded,
                    label: 'Insights',
                    onTap: openInsightsTab,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _ModuleQuickChip(
                    icon: Icons.person_outline_rounded,
                    label: 'You',
                    onTap: openSettingsTab,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // 3. Today's habits (interactive list or friendly empty state)
            SectionHeader(
              title: "Today's habits",
              trailingLabel: 'Open',
              onTrailingTap: openHabitsTab,
            ),
            const SizedBox(height: AppSpacing.xs),
            if (todayHabitsAsync.hasError)
              const InlineBanner(
                message: 'Unable to load today\'s habits.',
                tone: InlineBannerTone.error,
              )
            else if (todayHabits.isEmpty)
              _InlineEmptyState(
                icon: Icons.repeat_rounded,
                title: habitOverview.activeHabits == 0
                    ? 'Start your first habit'
                    : 'Nothing scheduled today',
                subtitle: habitOverview.activeHabits == 0
                    ? 'Build consistency with a daily, weekday, or custom routine.'
                    : 'Enjoy your off day or open Habits to review your schedule.',
                actionLabel: 'Add habit',
                onAction: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HabitFormScreen(),
                  ),
                ),
              )
            else
              GroupedCard(
                footerLabel: todayHabits.length > _maxPreviewItems
                    ? 'See all ${todayHabits.length} habits'
                    : null,
                onFooterTap: openHabitsTab,
                children: [
                  for (final entry in todayHabits.take(_maxPreviewItems))
                    _HabitQuickRow(
                      entry: entry,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              HabitDetailScreen(habitId: entry.habit.id),
                        ),
                      ),
                      onToggleComplete: () {
                        final nextStatus =
                            entry.status == HabitOccurrenceStatus.completed
                            ? HabitOccurrenceStatus.pending
                            : HabitOccurrenceStatus.completed;
                        ref
                            .read(habitControllerProvider)
                            .recordStatus(
                              habitId: entry.habit.id,
                              date: today,
                              status: nextStatus,
                            );
                      },
                    ),
                ],
              ),
            const SizedBox(height: AppSpacing.xl),

            // 4. Today's tasks (concise list, priority only when high/urgent)
            SectionHeader(
              title: "Today's tasks",
              trailingLabel: 'View all tasks',
              onTrailingTap: openTasksTab,
            ),
            const SizedBox(height: AppSpacing.xs),
            if (taskBoardAsync.hasError)
              const InlineBanner(
                message: 'Unable to load today\'s tasks.',
                tone: InlineBannerTone.error,
              )
            else if (relevantTasks.isEmpty)
              _InlineEmptyState(
                icon: Icons.task_alt_rounded,
                title: 'Start your first task',
                subtitle:
                    'Add a one-time task with a date, deadline, or priority.',
                actionLabel: 'Add task',
                onAction: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TaskFormScreen(),
                  ),
                ),
              )
            else
              GroupedCard(
                footerLabel: totalRelevantTasks > _maxPreviewItems
                    ? 'See all $totalRelevantTasks tasks'
                    : null,
                onFooterTap: openTasksTab,
                children: [
                  for (final task in relevantTasks.take(_maxPreviewItems))
                    _TaskQuickRow(
                      task: task,
                      today: today,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TaskDetailScreen(taskId: task.id),
                        ),
                      ),
                      onToggleComplete: () {
                        final controller = ref.read(taskControllerProvider);
                        if (task.status == TaskStatus.completed) {
                          controller.reopenTask(task.id);
                        } else {
                          controller.completeTask(task.id);
                        }
                      },
                    ),
                ],
              ),
            const SizedBox(height: AppSpacing.xl),

            // 5. Calm, clear Focus Summary, Journal Reminder & Goals preview
            GroupedCard(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: AppRadii.control,
                    ),
                    child: Icon(
                      Icons.timer_outlined,
                      size: AppIconSizes.md,
                      color: colorScheme.primary,
                    ),
                  ),
                  title: Text('Focus Timer', style: textTheme.titleSmall),
                  subtitle: Text(
                    focusTodayCount > 0
                        ? '${DateFormatting.formatMinutesCompact(focusTodayMinutes)} focused across $focusTodayCount ${focusTodayCount == 1 ? 'session' : 'sessions'} today.'
                        : 'Start a Pomodoro or custom session linked to a habit or task.',
                    style: textTheme.bodySmall,
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: AppIconSizes.md,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  onTap: openFocus,
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: hasJournalToday
                          ? semantic.successContainer
                          : colorScheme.surfaceContainer,
                      borderRadius: AppRadii.control,
                    ),
                    child: Icon(
                      hasJournalToday
                          ? Icons.check_circle_outline_rounded
                          : Icons.menu_book_outlined,
                      size: AppIconSizes.md,
                      color: hasJournalToday
                          ? semantic.success
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                  title: Text('My Diary', style: textTheme.titleSmall),
                  subtitle: Text(
                    DayForgeEncouragement.journalPrompt(
                      wroteToday: hasJournalToday,
                    ),
                    style: textTheme.bodySmall,
                  ),
                  trailing: hasJournalToday
                      ? Icon(
                          Icons.chevron_right_rounded,
                          size: AppIconSizes.md,
                          color: colorScheme.onSurfaceVariant,
                        )
                      : TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DiaryEditorScreen(),
                            ),
                          ),
                          child: const Text('Write'),
                        ),
                  onTap: openDiary,
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: AppRadii.control,
                    ),
                    child: Icon(
                      Icons.flag_outlined,
                      size: AppIconSizes.md,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  title: Row(
                    children: [
                      Text('Goals', style: textTheme.titleSmall),
                      const SizedBox(width: AppSpacing.xs),
                      AppPill.neutral(context: context, label: 'Coming soon'),
                    ],
                  ),
                  subtitle: Text(
                    'Long-term milestones and personal goals will arrive in a future update.',
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Prioritizes overdue tasks, then today's open tasks, then today's done.
  static List<TaskItem> _selectRelevantTasks(
    TaskBoardData? board,
    DateTime today,
  ) {
    if (board == null) return const [];
    final todayIso = DateFormatting.toIsoDate(today);
    final openToday = board.dateTasks
        .where((t) => !t.status.isClosed)
        .toList();
    final completedToday = board.completedTasks
        .where((t) => t.scheduledDate == todayIso)
        .toList();
    return [
      ...board.overdueTasks,
      ...openToday,
      ...completedToday,
    ];
  }
}

class _DailyProgressCard extends StatelessWidget {
  const _DailyProgressCard({
    required this.habitOverview,
    required this.taskOverview,
    required this.focusTodayMinutes,
    required this.bestCurrentStreak,
    required this.onHabitsTap,
    required this.onTasksTap,
  });

  final HabitOverview habitOverview;
  final TaskOverview taskOverview;
  final int focusTodayMinutes;
  final int bestCurrentStreak;
  final VoidCallback onHabitsTap;
  final VoidCallback onTasksTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final totalScheduled =
        habitOverview.scheduledToday + taskOverview.scheduledToday;
    final totalDone =
        habitOverview.completedToday + taskOverview.completedToday;
    final overallRatio = totalScheduled > 0
        ? (totalDone / totalScheduled).clamp(0.0, 1.0)
        : 0.0;

    final habitRatio = habitOverview.scheduledToday > 0
        ? (habitOverview.completedToday / habitOverview.scheduledToday)
            .clamp(0.0, 1.0)
        : 0.0;
    final habitDetail = habitOverview.activeHabits == 0
        ? 'No active habits yet'
        : habitOverview.scheduledToday == 0
        ? 'Nothing scheduled today'
        : habitOverview.partialToday > 0
        ? '${habitOverview.completedToday} done • ${habitOverview.partialToday} partial'
        : '${habitOverview.completedToday}/${habitOverview.scheduledToday} done';

    final taskRatio = taskOverview.scheduledToday > 0
        ? (taskOverview.completedToday / taskOverview.scheduledToday)
            .clamp(0.0, 1.0)
        : 0.0;
    final taskParts = <String>[];
    if (taskOverview.scheduledToday == 0) {
      taskParts.add('No tasks scheduled today');
    } else {
      taskParts.add(
        '${taskOverview.pendingToday} pending • '
        '${taskOverview.completedToday} done',
      );
    }
    if (taskOverview.totalEstimatedMinutesToday > 0) {
      taskParts.add(
        '${DateFormatting.formatMinutesCompact(taskOverview.totalEstimatedMinutesToday)} est.',
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (totalScheduled > 0) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  AnimatedProgressRing(
                    value: overallRatio,
                    size: 62,
                    strokeWidth: 6,
                    color: overallRatio >= 1.0
                        ? semantic.success
                        : colorScheme.primary,
                    centerLabel: '${(overallRatio * 100).round()}%',
                    semanticsLabel: 'Overall daily completion',
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Daily completion', style: textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          '$totalDone of $totalScheduled items done'
                          '${focusTodayMinutes > 0 ? ' • ${DateFormatting.formatMinutesCompact(focusTodayMinutes)} focused' : ''}',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
          ],
          _ProgressRow(
            icon: Icons.repeat_rounded,
            label: 'Habits',
            valueLabel: habitOverview.scheduledToday > 0
                ? '${habitOverview.completedToday}/${habitOverview.scheduledToday}'
                : '—',
            subtitle: habitDetail,
            badgeLabel: bestCurrentStreak > 0 ? '${bestCurrentStreak}d streak' : null,
            badgeIcon: bestCurrentStreak > 0
                ? Icons.local_fire_department_rounded
                : null,
            badgeColor: colorScheme.primary,
            badgeBackground: colorScheme.primaryContainer,
            progress: habitRatio,
            showBar: habitOverview.scheduledToday > 0,
            barColor: colorScheme.primary,
            onTap: onHabitsTap,
          ),
          const Divider(),
          _ProgressRow(
            icon: Icons.task_alt_rounded,
            label: 'Tasks',
            valueLabel: taskOverview.scheduledToday > 0
                ? '${taskOverview.completedToday}/${taskOverview.scheduledToday}'
                : '—',
            subtitle: taskParts.join(' • '),
            badgeLabel: taskOverview.overdueCount > 0
                ? '${taskOverview.overdueCount} overdue'
                : null,
            badgeColor: semantic.error,
            badgeBackground: semantic.errorContainer,
            progress: taskRatio,
            showBar: taskOverview.scheduledToday > 0,
            barColor: semantic.success,
            onTap: onTasksTap,
          ),
        ],
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.icon,
    required this.label,
    required this.valueLabel,
    required this.subtitle,
    required this.progress,
    required this.showBar,
    required this.barColor,
    required this.onTap,
    this.badgeLabel,
    this.badgeIcon,
    this.badgeColor,
    this.badgeBackground,
  });

  final IconData icon;
  final String label;
  final String valueLabel;
  final String subtitle;
  final double progress;
  final bool showBar;
  final Color barColor;
  final VoidCallback onTap;
  final String? badgeLabel;
  final IconData? badgeIcon;
  final Color? badgeColor;
  final Color? badgeBackground;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: AppIconSizes.sm,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(child: Text(label, style: textTheme.titleSmall)),
                if (badgeLabel != null && badgeColor != null) ...[
                  AppPill(
                    label: badgeLabel!,
                    icon: badgeIcon,
                    foreground: badgeColor!,
                    background:
                        badgeBackground ?? badgeColor!.withValues(alpha: 0.14),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Text(
                  valueLabel,
                  style: textTheme.titleSmall?.copyWith(
                    color: showBar
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            if (showBar) ...[
              AnimatedLinearBar(
                value: progress,
                height: 6,
                color: barColor,
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Text(subtitle, style: textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _ModuleQuickChip extends StatelessWidget {
  const _ModuleQuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.control,
        side: BorderSide(color: context.semanticColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppIconSizes.xs, color: scheme.primary),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitQuickRow extends StatelessWidget {
  const _HabitQuickRow({
    required this.entry,
    required this.onTap,
    required this.onToggleComplete,
  });

  final ScheduledHabitEntry entry;
  final VoidCallback onTap;
  final VoidCallback onToggleComplete;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final status = entry.status;
    final isCompleted = status == HabitOccurrenceStatus.completed;
    final isPartial = status == HabitOccurrenceStatus.partial;
    final isSkipped = status == HabitOccurrenceStatus.skipped;

    final circleColor = isCompleted
        ? semantic.success
        : isPartial
        ? semantic.warning
        : isSkipped
        ? colorScheme.onSurfaceVariant
        : semantic.border;

    final metaParts = <String>[];
    if (entry.habit.targetDurationMinutes != null &&
        entry.habit.targetDurationMinutes! > 0) {
      metaParts.add(
        DateFormatting.formatMinutesCompact(entry.habit.targetDurationMinutes!),
      );
    }
    if (isPartial && entry.actualMinutes > 0) {
      metaParts.add('${entry.actualMinutes}m logged');
    } else if (isSkipped) {
      metaParts.add('Skipped');
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Semantics(
              button: true,
              label: isCompleted
                  ? 'Mark ${entry.habit.title} pending'
                  : 'Complete ${entry.habit.title}',
              child: InkResponse(
                onTap: onToggleComplete,
                radius: 20,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCompleted
                        ? semantic.successContainer
                        : isPartial
                        ? semantic.warningContainer
                        : Colors.transparent,
                    border: Border.all(color: circleColor, width: 1.6),
                  ),
                  child: isCompleted
                      ? Icon(
                          Icons.check_rounded,
                          size: AppIconSizes.xs,
                          color: semantic.success,
                        )
                      : isPartial
                      ? Icon(
                          Icons.timelapse_rounded,
                          size: AppIconSizes.xs,
                          color: semantic.warning,
                        )
                      : isSkipped
                      ? Icon(
                          Icons.remove_rounded,
                          size: AppIconSizes.xs,
                          color: colorScheme.onSurfaceVariant,
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.habit.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      decoration: isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                      color: isCompleted || isSkipped
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.onSurface,
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(metaParts.join(' • '), style: textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: AppIconSizes.sm,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskQuickRow extends StatelessWidget {
  const _TaskQuickRow({
    required this.task,
    required this.today,
    required this.onTap,
    required this.onToggleComplete,
  });

  final TaskItem task;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onToggleComplete;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isCompleted = task.status == TaskStatus.completed;
    final isOverdue = task.isOverdueOn(today);
    final showPriority =
        !isCompleted &&
        (task.priority == TaskPriority.urgent ||
            task.priority == TaskPriority.high);

    final priorityColor = task.priority == TaskPriority.urgent
        ? semantic.error
        : semantic.warning;
    final priorityBg = task.priority == TaskPriority.urgent
        ? semantic.errorContainer
        : semantic.warningContainer;

    final metaParts = <String>[];
    if (isOverdue) {
      metaParts.add('Overdue');
    }
    if (task.estimatedDurationMinutes != null &&
        task.estimatedDurationMinutes! > 0) {
      metaParts.add(
        DateFormatting.formatMinutesCompact(task.estimatedDurationMinutes!),
      );
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Semantics(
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
                    borderRadius: BorderRadius.circular(AppRadii.xs),
                    color: isCompleted
                        ? semantic.successContainer
                        : Colors.transparent,
                    border: Border.all(
                      color: isCompleted
                          ? semantic.success
                          : isOverdue
                          ? semantic.error
                          : semantic.border,
                      width: 1.6,
                    ),
                  ),
                  child: isCompleted
                      ? Icon(
                          Icons.check_rounded,
                          size: AppIconSizes.xs,
                          color: semantic.success,
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      decoration: isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                      color: isCompleted
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.onSurface,
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' • '),
                      style: textTheme.bodySmall?.copyWith(
                        color: isOverdue
                            ? semantic.error
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (showPriority) ...[
              const SizedBox(width: AppSpacing.xs),
              AppPill(
                label: task.priority.label,
                foreground: priorityColor,
                background: priorityBg,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InlineEmptyState extends StatelessWidget {
  const _InlineEmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: AppRadii.control,
              ),
              child: Icon(
                icon,
                size: AppIconSizes.md,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(subtitle, style: textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            TextButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}


