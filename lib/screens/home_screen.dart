import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_destination.dart';
import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/navigation_provider.dart';
import '../widgets/section_header.dart';
import '../widgets/summary_metric_card.dart';
import 'focus_timer_screen.dart';

/// Initial DayForge dashboard keeping recurring habits and one-time tasks
/// visibly and architecturally separate.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(currentDateProvider);
    final habitOverviewAsync = ref.watch(habitOverviewProvider);
    final taskOverviewAsync = ref.watch(taskOverviewProvider);

    final habitOverview = habitOverviewAsync.value ?? HabitOverview.empty;
    final taskOverview = taskOverviewAsync.value ?? TaskOverview.empty;

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('DayForge'),
        actions: [
          IconButton(
            tooltip: 'Focus Timer',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const FocusTimerScreen(),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: Icon(
                Icons.cloud_off_rounded,
                size: 14,
                color: colorScheme.primary,
              ),
              label: Text(
                'Offline',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              backgroundColor: colorScheme.surface,
              side: BorderSide(color: colorScheme.outline),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              DateFormatting.formatHeaderDate(today),
              style: textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Habits and daily tasks are tracked separately on your device.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Today at a glance'),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final habitsCard = SummaryMetricCard(
                  icon: Icons.repeat_rounded,
                  title: 'Habits',
                  primaryValue:
                      '${habitOverview.completedToday}/${habitOverview.scheduledToday}',
                  subtitle: habitOverview.activeHabits == 0
                      ? 'No active habits yet'
                      : 'Scheduled today',
                  caption: habitOverview.partialToday > 0
                      ? '${habitOverview.partialToday} partial today'
                      : '${habitOverview.pausedHabits} paused',
                  onTap: () => ref
                      .read(navigationProvider.notifier)
                      .select(AppDestination.habits),
                );

                final tasksCard = SummaryMetricCard(
                  icon: Icons.task_alt_rounded,
                  title: 'Tasks',
                  primaryValue:
                      '${taskOverview.completedToday}/${taskOverview.scheduledToday}',
                  subtitle: taskOverview.scheduledToday == 0
                      ? 'No tasks scheduled today'
                      : '${taskOverview.pendingToday} pending • '
                            '${taskOverview.completedToday} done',
                  caption: taskOverview.overdueCount > 0
                      ? '${taskOverview.overdueCount} overdue'
                      : taskOverview.totalEstimatedMinutesToday > 0
                      ? '${DateFormatting.formatMinutesCompact(taskOverview.totalEstimatedMinutesToday)} est. today'
                      : 'One-time items only',
                  onTap: () => ref
                      .read(navigationProvider.notifier)
                      .select(AppDestination.tasks),
                );

                if (constraints.maxWidth < 340) {
                  return Column(
                    children: [
                      habitsCard,
                      const SizedBox(height: 12),
                      tasksCard,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: habitsCard),
                    const SizedBox(width: 12),
                    Expanded(child: tasksCard),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            SectionHeader(
              title: 'Recurring habits',
              trailingLabel: 'Open',
              onTrailingTap: () => ref
                  .read(navigationProvider.notifier)
                  .select(AppDestination.habits),
            ),
            const SizedBox(height: 8),
            _OverviewPlaceholderCard(
              icon: Icons.repeat_rounded,
              title: habitOverview.activeHabits == 0
                  ? 'No recurring habits created'
                  : '${habitOverview.activeHabits} active habit definition(s)',
              description:
                  'Each habit is stored once and tracks its own completion '
                  'record per scheduled date.',
              hasError: habitOverviewAsync.hasError,
            ),
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Date-specific tasks',
              trailingLabel: 'View all tasks',
              onTrailingTap: () => ref
                  .read(navigationProvider.notifier)
                  .select(AppDestination.tasks),
            ),
            const SizedBox(height: 8),
            _OverviewPlaceholderCard(
              icon: Icons.event_note_rounded,
              title: taskOverview.scheduledToday == 0 &&
                      taskOverview.overdueCount == 0
                  ? 'No tasks scheduled for today'
                  : '${taskOverview.pendingToday} pending • '
                        '${taskOverview.completedToday} completed today',
              description: taskOverview.overdueCount > 0 ||
                      taskOverview.totalEstimatedMinutesToday > 0
                  ? '${taskOverview.overdueCount} overdue • Estimated time '
                        'today: ${DateFormatting.formatMinutesCompact(taskOverview.totalEstimatedMinutesToday)}.'
                  : 'One-time tasks hold a date, optional deadline, priority, '
                        'and category. They never repeat automatically.',
              hasError: taskOverviewAsync.hasError,
            ),
            const SizedBox(height: 20),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.timer_outlined,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                ),
                title: Text('Focus Timer', style: textTheme.titleSmall),
                subtitle: Text(
                  'Pomodoro cycles & custom focus sessions linked to habits or '
                  'tasks.',
                  style: textTheme.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FocusTimerScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            Card(
              color: colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.storage_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Offline-first local storage',
                            style: textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'No accounts or cloud services. View live SQLCipher '
                            'encryption, PIN lock, and backup status in Settings.',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewPlaceholderCard extends StatelessWidget {
  const _OverviewPlaceholderCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.hasError,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              hasError ? Icons.error_outline_rounded : icon,
              size: 20,
              color: hasError
                  ? colorScheme.error
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasError ? 'Unable to load local records' : title,
                    style: textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(description, style: textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
