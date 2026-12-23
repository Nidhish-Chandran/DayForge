import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/habit_providers.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/habit_card.dart';
import '../widgets/habit_completion_sheet.dart';
import '../widgets/section_header.dart';
import 'habit_detail_screen.dart';
import 'habit_form_screen.dart';

/// Complete Habits screen featuring today's scheduled occurrences, progress,
/// duration tracking, filter tabs (All/Active/Paused/Archived), and Add Habit.
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Synchronize today's occurrences and mark strictly past pending as missed.
    ref.watch(habitSyncProvider);

    final today = ref.watch(currentDateProvider);
    final activeFilter = ref.watch(habitFilterProvider);
    final todayHabitsAsync = ref.watch(todayScheduledHabitsProvider);
    final filteredHabitsAsync = ref.watch(filteredHabitsProvider);

    final todayHabits = todayHabitsAsync.value ?? const <ScheduledHabitEntry>[];
    final filteredHabits =
        filteredHabitsAsync.value ?? const <ScheduledHabitEntry>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const HabitFormScreen()),
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add habit'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
          children: [
            Text(
              DateFormatting.formatHeaderDate(today),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const SectionHeader(title: "Today's scheduled habits"),
            const SizedBox(height: 8),
            if (todayHabitsAsync.isLoading && todayHabits.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (todayHabits.isEmpty)
              const EmptyStateView(
                icon: Icons.repeat_rounded,
                title: 'No habits scheduled today',
                description:
                    'Add a recurring habit with a daily, weekday, weekend, or '
                    'custom schedule. Each scheduled date gets its own '
                    'completion record automatically.',
              )
            else ...[
              for (final entry in todayHabits) ...[
                HabitCard(
                  entry: entry,
                  showCompletionControl: true,
                  onTap: () => _openDetail(context, entry.habit.id),
                  onStatusTap: () => _openCompletionSheet(
                    context,
                    ref,
                    entry,
                    today,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
            const SizedBox(height: 20),
            const SectionHeader(title: 'All habits'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final filter in HabitFilter.values)
                  ChoiceChip(
                    label: Text(filter.label),
                    selected: activeFilter == filter,
                    onSelected: (_) =>
                        ref.read(habitFilterProvider.notifier).select(filter),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (filteredHabits.isEmpty)
              EmptyStateView(
                icon: _emptyFilterIcon(activeFilter),
                title: _emptyFilterTitle(activeFilter),
                description: _emptyFilterDescription(activeFilter),
              )
            else ...[
              for (final entry in filteredHabits) ...[
                HabitCard(
                  entry: entry,
                  showCompletionControl: false,
                  onTap: () => _openDetail(context, entry.habit.id),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ],
        ),
      ),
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
