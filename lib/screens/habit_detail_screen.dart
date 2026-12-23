import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/habit_providers.dart';
import '../widgets/habit_calendar_grid.dart';
import '../widgets/habit_completion_sheet.dart';
import '../widgets/section_header.dart';
import 'habit_form_screen.dart';

/// Dedicated detail view for a single habit showing streaks, tracked time,
/// streak rules, interactive calendar history, recent records, and lifecycle
/// actions (edit, pause/resume, archive/unarchive, delete).
class HabitDetailScreen extends ConsumerWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final int habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(habitDetailProvider(habitId));
    final today = ref.watch(currentDateProvider);

    return detailAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Habit details')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Habit details')),
        body: Center(child: Text('Unable to load habit: $error')),
      ),
      data: (detail) {
        if (detail == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Habit details')),
            body: const Center(child: Text('Habit no longer exists.')),
          );
        }

        final habit = detail.habit;
        final stats = detail.stats;
        final colorScheme = Theme.of(context).colorScheme;
        final textTheme = Theme.of(context).textTheme;

        return Scaffold(
          appBar: AppBar(
            title: Text(habit.title),
            actions: [
              IconButton(
                tooltip: 'Edit habit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => HabitFormScreen(existing: habit),
                    ),
                  );
                },
              ),
              PopupMenuButton<String>(
                onSelected: (action) =>
                    _handleMenuAction(context, ref, habit, action),
                itemBuilder: (context) => [
                  if (!habit.isArchived)
                    PopupMenuItem(
                      value: habit.isPaused ? 'resume' : 'pause',
                      child: Text(habit.isPaused ? 'Resume habit' : 'Pause habit'),
                    ),
                  PopupMenuItem(
                    value: habit.isArchived ? 'unarchive' : 'archive',
                    child: Text(
                      habit.isArchived ? 'Unarchive habit' : 'Archive habit',
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete permanently',
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                if (habit.isArchived || habit.isPaused) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colorScheme.outline),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          habit.isArchived
                              ? Icons.archive_outlined
                              : Icons.pause_circle_outline_rounded,
                          size: 18,
                          color: habit.isArchived
                              ? colorScheme.onSurfaceVariant
                              : colorScheme.tertiary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            habit.isArchived
                                ? 'Archived — hidden from daily schedules; full '
                                      'history is preserved.'
                                : 'Paused — no new occurrences are generated '
                                      'until resumed.',
                            style: textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (habit.description.isNotEmpty) ...[
                          Text(habit.description, style: textTheme.bodyMedium),
                          const SizedBox(height: 12),
                        ],
                        _MetaRow(
                          icon: Icons.repeat_rounded,
                          label: 'Frequency',
                          value: habit.frequencyLabel,
                        ),
                        const SizedBox(height: 8),
                        _MetaRow(
                          icon: Icons.timer_outlined,
                          label: 'Target duration',
                          value: DateFormatting.formatDuration(
                            habit.targetDurationMinutes,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _MetaRow(
                          icon: Icons.date_range_rounded,
                          label: 'Active period',
                          value: habit.endDate != null
                              ? '${DateFormatting.formatShortDate(DateFormatting.parseIsoDate(habit.startDate))} → '
                                    '${DateFormatting.formatShortDate(DateFormatting.parseIsoDate(habit.endDate!))}'
                              : 'From ${DateFormatting.formatShortDate(DateFormatting.parseIsoDate(habit.startDate))}',
                        ),
                        if (habit.categoryName != null) ...[
                          const SizedBox(height: 8),
                          _MetaRow(
                            icon: Icons.label_outline_rounded,
                            label: 'Category',
                            value: habit.categoryName!,
                          ),
                        ],
                        if (habit.reminderLabel != null) ...[
                          const SizedBox(height: 8),
                          _MetaRow(
                            icon: Icons.notifications_none_rounded,
                            label: 'Reminder (saved)',
                            value: habit.reminderLabel!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Progress & streaks'),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.8,
                  children: [
                    _StatTile(
                      label: 'Current streak',
                      value: '${stats.currentStreak} day(s)',
                      accent: colorScheme.primary,
                    ),
                    _StatTile(
                      label: 'Best streak',
                      value: '${stats.bestStreak} day(s)',
                      accent: colorScheme.primary,
                    ),
                    _StatTile(
                      label: 'Completed days',
                      value: '${stats.totalCompletedDays}',
                    ),
                    _StatTile(
                      label: 'Tracked time',
                      value: DateFormatting.formatMinutesCompact(
                        stats.totalActualMinutes,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Card(
                  color: colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Streak rules (scheduled, non-paused days only): '
                      'Completed adds +1. Skipped preserves your streak. '
                      'Partial tracks real minutes without counting as a full '
                      'completion and resets the streak after the day ends. '
                      'Missed resets to 0. Pending today never breaks your '
                      'streak before the day ends.',
                      style: textTheme.bodySmall,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Calendar history'),
                const SizedBox(height: 10),
                HabitCalendarGrid(
                  habit: habit,
                  occurrencesByDate: detail.occurrencesByDate,
                  pauseWindows: detail.pauseWindows,
                  today: today,
                  onDateTap: (date) => _editOccurrence(
                    context,
                    ref,
                    habit,
                    date,
                    today,
                    detail.occurrencesByDate[DateFormatting.toIsoDate(date)],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Recent history'),
                const SizedBox(height: 8),
                if (detail.recentHistory.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No completion records logged yet.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: [
                        for (
                          var i = 0;
                          i < detail.recentHistory.length && i < 15;
                          i++
                        ) ...[
                          _HistoryRow(
                            record: detail.recentHistory[i],
                            onTap: () {
                              final date = DateFormatting.parseIsoDate(
                                detail.recentHistory[i].occurrenceDate,
                              );
                              if (!DateFormatting.isAfterDay(date, today)) {
                                _editOccurrence(
                                  context,
                                  ref,
                                  habit,
                                  date,
                                  today,
                                  detail.recentHistory[i],
                                );
                              }
                            },
                          ),
                          if (i < detail.recentHistory.length - 1 && i < 14)
                            const Divider(),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _editOccurrence(
    BuildContext context,
    WidgetRef ref,
    HabitDefinition habit,
    DateTime date,
    DateTime today,
    HabitOccurrenceRecord? existing,
  ) async {
    final update = await showHabitCompletionSheet(
      context: context,
      habit: habit,
      date: date,
      isPastDate: DateFormatting.isBeforeDay(date, today),
      existing: existing,
    );
    if (update == null) return;

    await ref.read(habitControllerProvider).recordStatus(
      habitId: habit.id,
      date: date,
      status: update.status,
      actualDurationMinutes: update.actualDurationMinutes,
      notes: update.notes,
    );
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    HabitDefinition habit,
    String action,
  ) async {
    final controller = ref.read(habitControllerProvider);
    switch (action) {
      case 'pause':
        await controller.pauseHabit(habit.id);
        break;
      case 'resume':
        await controller.resumeHabit(habit.id);
        break;
      case 'archive':
        await controller.archiveHabit(habit.id);
        break;
      case 'unarchive':
        await controller.unarchiveHabit(habit.id);
        break;
      case 'delete':
        final decision = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete habit permanently?'),
            content: const Text(
              'Deleting this habit permanently removes the habit definition '
              'AND all of its historical completion and pause records.\n\n'
              'Choose Archive instead if you want to hide it while keeping '
              'its history.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop('cancel'),
                child: const Text('Cancel'),
              ),
              if (!habit.isArchived)
                TextButton(
                  onPressed: () => Navigator.of(context).pop('archive'),
                  child: const Text('Archive instead'),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: () => Navigator.of(context).pop('delete'),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (decision == 'archive') {
          await controller.archiveHabit(habit.id);
        } else if (decision == 'delete') {
          await controller.deleteHabit(habit.id);
          if (context.mounted) {
            Navigator.of(context).pop();
          }
        }
        break;
    }
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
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
    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text('$label: ', style: textTheme.bodySmall),
        Expanded(
          child: Text(
            value,
            style: textTheme.bodyMedium,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              value,
              style: textTheme.titleLarge?.copyWith(color: accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.record, required this.onTap});

  final HabitOccurrenceRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateFormatting.parseIsoDate(record.occurrenceDate);
    final minutesText = record.actualDurationMinutes != null &&
            record.actualDurationMinutes! > 0
        ? ' • ${DateFormatting.formatMinutesCompact(record.actualDurationMinutes!)}'
        : '';

    return ListTile(
      dense: true,
      title: Text(DateFormatting.formatShortDate(date)),
      subtitle: Text(
        '${record.status.label}$minutesText'
        '${record.notes.isNotEmpty ? ' — ${record.notes}' : ''}',
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
      onTap: onTap,
    );
  }
}
