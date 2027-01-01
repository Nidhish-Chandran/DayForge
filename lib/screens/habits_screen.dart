import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../providers/analytics_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/habit_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_linear_bar.dart';
import '../widgets/app_pill.dart';
import '../widgets/dayforge_encouragement.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/grouped_card.dart';
import '../widgets/habit_card.dart';
import '../widgets/habit_completion_sheet.dart';
import '../widgets/section_header.dart';
import 'habit_detail_screen.dart';
import 'habit_form_screen.dart';

/// Redesigned Habits screen with compact daily progress, grouped occurrence
/// list, semantic status indicators, filter bar, and clean empty states.
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Synchronize today's occurrences and mark strictly past pending as missed.
    ref.watch(habitSyncProvider);

    final today = ref.watch(currentDateProvider);
    final activeFilter = ref.watch(habitFilterProvider);
    final overview =
        ref.watch(habitOverviewProvider).value ?? HabitOverview.empty;
    final todayHabitsAsync = ref.watch(todayScheduledHabitsProvider);
    final filteredHabitsAsync = ref.watch(filteredHabitsProvider);
    final analytics = ref.watch(insightsSnapshotProvider).value;

    final todayHabits = todayHabitsAsync.value ?? const <ScheduledHabitEntry>[];
    final filteredHabits =
        filteredHabitsAsync.value ?? const <ScheduledHabitEntry>[];
    final streaksByHabitId = <int, int>{
      if (analytics != null)
        for (final item in analytics.habitSummary.habitBreakdown)
          item.habitId: item.currentStreak,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add habit'),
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
            Text(
              DateFormatting.formatHeaderDate(today),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),

            // Compact daily progress summary
            _HabitsProgressCard(
              overview: overview,
              bestCurrentStreak:
                  analytics?.habitSummary.bestCurrentStreak ?? 0,
              bestEverStreak: analytics?.habitSummary.bestEverStreak ?? 0,
            ),
            const SizedBox(height: AppSpacing.xl),

            // Today's scheduled habits
            const SectionHeader(title: "Today's scheduled habits"),
            const SizedBox(height: AppSpacing.xs),
            if (todayHabitsAsync.isLoading && todayHabits.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (todayHabits.isEmpty)
              EmptyStateView(
                icon: Icons.repeat_rounded,
                title: 'No habits scheduled today',
                description:
                    'Create a recurring habit with a daily, weekday, weekend, '
                    'or custom schedule. Each scheduled date tracks its own '
                    'completion record automatically.',
                actionLabel: 'Create first habit',
                onAction: () => _openForm(context),
              )
            else
              GroupedCard(
                children: [
                  for (final entry in todayHabits)
                    HabitCard(
                      entry: entry,
                      showCompletionControl: true,
                      embedded: true,
                      currentStreak: streaksByHabitId[entry.habit.id],
                      onTap: () => _openDetail(context, entry.habit.id),
                      onStatusTap: () => _openCompletionSheet(
                        context,
                        ref,
                        entry,
                        today,
                      ),
                    ),
                ],
              ),
            const SizedBox(height: AppSpacing.xl),

            // Library & filter bar
            const SectionHeader(title: 'All habits'),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in HabitFilter.values) ...[
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: activeFilter == filter,
                      onSelected: (_) =>
                          ref.read(habitFilterProvider.notifier).select(filter),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (filteredHabits.isEmpty)
              EmptyStateView(
                icon: _emptyFilterIcon(activeFilter),
                title: _emptyFilterTitle(activeFilter),
                description: _emptyFilterDescription(activeFilter),
                actionLabel: activeFilter == HabitFilter.all
                    ? 'New habit'
                    : null,
                onAction: activeFilter == HabitFilter.all
                    ? () => _openForm(context)
                    : null,
              )
            else
              GroupedCard(
                children: [
                  for (final entry in filteredHabits)
                    HabitCard(
                      entry: entry,
                      showCompletionControl: false,
                      embedded: true,
                      currentStreak: entry.habit.isArchived
                          ? null
                          : streaksByHabitId[entry.habit.id],
                      onTap: () => _openDetail(context, entry.habit.id),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  void _openForm(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const HabitFormScreen()),
    );
  }

  void _openDetail(BuildContext context, int habitId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HabitDetailScreen(habitId: habitId),
      ),
    );
  }

  Future<void> _openCompletionSheet(
    BuildContext context,
    WidgetRef ref,
    ScheduledHabitEntry entry,
    DateTime today,
  ) async {
    final update = await showHabitCompletionSheet(
      context: context,
      habit: entry.habit,
      date: today,
      isPastDate: false,
      existing: entry.occurrence,
    );
    if (update == null) return;

    await ref.read(habitControllerProvider).recordStatus(
      habitId: entry.habit.id,
      date: today,
      status: update.status,
      actualDurationMinutes: update.actualDurationMinutes,
      notes: update.notes,
    );
  }

  IconData _emptyFilterIcon(HabitFilter filter) {
    return switch (filter) {
      HabitFilter.all => Icons.repeat_rounded,
      HabitFilter.active => Icons.check_circle_outline_rounded,
      HabitFilter.paused => Icons.pause_circle_outline_rounded,
      HabitFilter.archived => Icons.archive_outlined,
    };
  }

  String _emptyFilterTitle(HabitFilter filter) {
    return switch (filter) {
      HabitFilter.all => 'No habits created yet',
      HabitFilter.active => 'No active habits',
      HabitFilter.paused => 'No paused habits',
      HabitFilter.archived => 'No archived habits',
    };
  }

  String _emptyFilterDescription(HabitFilter filter) {
    return switch (filter) {
      HabitFilter.all =>
        'Tap "Add habit" to create your first recurring habit.',
      HabitFilter.active =>
        'Active habits appear here when they are running and not archived.',
      HabitFilter.paused =>
        'Paused habits stop generating new occurrences until you resume them.',
      HabitFilter.archived =>
        'Archived habits are hidden from schedules while preserving full '
            'completion history.',
    };
  }
}

class _HabitsProgressCard extends StatelessWidget {
  const _HabitsProgressCard({
    required this.overview,
    required this.bestCurrentStreak,
    required this.bestEverStreak,
  });

  final HabitOverview overview;
  final int bestCurrentStreak;
  final int bestEverStreak;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    final hasScheduled = overview.scheduledToday > 0;
    final ratio = hasScheduled
        ? (overview.completedToday / overview.scheduledToday).clamp(0.0, 1.0)
        : 0.0;
    final allDone =
        hasScheduled && overview.completedToday >= overview.scheduledToday;

    final summaryParts = <String>[];
    if (!hasScheduled) {
      summaryParts.add(
        overview.activeHabits == 0
            ? 'No active habits yet'
            : 'Rest day — nothing scheduled',
      );
    } else {
      summaryParts.add(
        '${overview.completedToday} of ${overview.scheduledToday} completed',
      );
      if (overview.partialToday > 0) {
        summaryParts.add('${overview.partialToday} partial');
      }
    }
    if (overview.pausedHabits > 0) {
      summaryParts.add('${overview.pausedHabits} paused');
    }

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Today\'s progress', style: textTheme.labelMedium),
                      const SizedBox(height: 2),
                      Text(
                        hasScheduled
                            ? '${overview.completedToday}/${overview.scheduledToday}'
                            : '—',
                        style: textTheme.headlineSmall?.copyWith(
                          color: allDone
                              ? semantic.success
                              : colorScheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                if (bestCurrentStreak > 0)
                  AppPill(
                    label: '${bestCurrentStreak}d streak',
                    icon: Icons.local_fire_department_rounded,
                    foreground: colorScheme.primary,
                    background: colorScheme.primaryContainer,
                  )
                else if (bestEverStreak > 0)
                  AppPill.neutral(
                    context: context,
                    label: 'Best ${bestEverStreak}d',
                    icon: Icons.emoji_events_outlined,
                  ),
              ],
            ),
            if (hasScheduled) ...[
              const SizedBox(height: AppSpacing.sm),
              AnimatedLinearBar(
                value: ratio,
                height: 6,
                color: allDone ? semantic.success : colorScheme.primary,
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(summaryParts.join(' • '), style: textTheme.bodySmall),
            const SizedBox(height: 2),
            Text(
              DayForgeEncouragement.habitDayTone(
                completed: overview.completedToday,
                scheduled: overview.scheduledToday,
                partial: overview.partialToday,
              ),
              style: textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
