import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/habit_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_pill.dart';
import '../widgets/grouped_card.dart';
import '../widgets/habit_calendar_grid.dart';
import '../widgets/habit_completion_sheet.dart';
import '../widgets/inline_banner.dart';
import '../widgets/section_header.dart';
import '../widgets/summary_metric_card.dart';
import 'habit_form_screen.dart';

/// Redesigned detail view for a single habit displaying schedule metadata,
/// streaks, calendar history, recent completion records, and lifecycle actions.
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
        body: Padding(
          padding: AppSpacing.pagePadding,
          child: InlineBanner(
            message: 'Unable to load habit: $error',
            tone: InlineBannerTone.error,
          ),
        ),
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
        final semantic = context.semanticColors;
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
                      child:
                          Text(habit.isPaused ? 'Resume habit' : 'Pause habit'),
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
                      style: TextStyle(color: semantic.error),
                    ),
                  ),
                ],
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
                if (habit.isArchived) ...[
                  const InlineBanner(
                    message:
                        'Archived — hidden from daily schedules; full history '
                        'is preserved.',
                    tone: InlineBannerTone.info,
                    icon: Icons.archive_outlined,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ] else if (habit.isPaused) ...[
                  const InlineBanner(
                    message:
                        'Paused — no new occurrences are generated until '
                        'resumed.',
                    tone: InlineBannerTone.warning,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],

                // Hero summary tags
                if (habit.description.isNotEmpty) ...[
                  Text(habit.description, style: textTheme.bodyMedium),
                  const SizedBox(height: AppSpacing.xs),
                ],
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    AppPill.neutral(
                      context: context,
                      label: habit.frequencyLabel,
                      icon: Icons.repeat_rounded,
                    ),
                    if (habit.categoryName != null)
                      AppPill.neutral(
                        context: context,
                        label: habit.categoryName!,
                        icon: Icons.label_outline_rounded,
                      ),
                    if (habit.targetDurationMinutes != null &&
                        habit.targetDurationMinutes! > 0)
                      AppPill.neutral(
                        context: context,
                        label: DateFormatting.formatDuration(
                          habit.targetDurationMinutes,
                        ),
                        icon: Icons.timer_outlined,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Key metrics grid
                const SectionHeader(title: 'Progress & streaks'),
                const SizedBox(height: AppSpacing.xs),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: AppSpacing.xs,
                  crossAxisSpacing: AppSpacing.xs,
                  childAspectRatio: 1.7,
                  children: [
                    SummaryMetricCard(
                      label: 'Current streak',
                      value: '${stats.currentStreak}d',
                      icon: Icons.local_fire_department_rounded,
                      accent: stats.currentStreak > 0
                          ? colorScheme.primary
                          : null,
                    ),
                    SummaryMetricCard(
                      label: 'Best streak',
                      value: '${stats.bestStreak}d',
                      icon: Icons.emoji_events_outlined,
                      accent:
                          stats.bestStreak > 0 ? colorScheme.primary : null,
                    ),
                    SummaryMetricCard(
                      label: 'Completed days',
                      value: '${stats.totalCompletedDays}',
                      icon: Icons.check_circle_outline_rounded,
                    ),
                    SummaryMetricCard(
                      label: 'Tracked time',
                      value: DateFormatting.formatMinutesCompact(
                        stats.totalActualMinutes,
                      ),
                      icon: Icons.schedule_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Card(
                  child: ExpansionTile(
                    leading: Icon(
                      Icons.help_outline_rounded,
                      size: AppIconSizes.sm,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      'How streaks are calculated',
                      style: textTheme.labelLarge,
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.md,
                        ),
                        child: Text(
                          'Streaks evaluate scheduled, non-paused days only. '
                          'Completed adds +1. Skipped preserves your streak. '
                          'Partial tracks real minutes without counting as a '
                          'full completion and resets the streak after the day '
                          'ends. Missed resets to 0. Pending today never breaks '
                          'your streak before the day ends.',
                          style: textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // Calendar history
                const SectionHeader(title: 'Calendar history'),
                const SizedBox(height: AppSpacing.xs),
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
                const SizedBox(height: AppSpacing.xl),

                // Schedule metadata
                const SectionHeader(title: 'Schedule & reminder'),
                const SizedBox(height: AppSpacing.xs),
                GroupedCard(
                  children: [
                    _MetaRow(
                      icon: Icons.date_range_rounded,
                      label: 'Active period',
                      value: habit.endDate != null
                          ? '${DateFormatting.formatShortDate(DateFormatting.parseIsoDate(habit.startDate))} → '
                                '${DateFormatting.formatShortDate(DateFormatting.parseIsoDate(habit.endDate!))}'
                          : 'From ${DateFormatting.formatShortDate(DateFormatting.parseIsoDate(habit.startDate))}',
                    ),
                    if (habit.reminderLabel != null)
                      _MetaRow(
                        icon: Icons.notifications_none_rounded,
                        label: habit.reminderEnabled
                            ? 'Reminder'
                            : 'Reminder (off)',
                        value: habit.reminderLabel!,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),

                // Recent history
                const SectionHeader(title: 'Recent history'),
                const SizedBox(height: AppSpacing.xs),
                if (detail.recentHistory.isEmpty)
                  Card(
                    child: Padding(
                      padding: AppSpacing.cardPadding,
                      child: Text(
                        'No completion records logged yet.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  )
                else
                  GroupedCard(
                    children: [
                      for (
                        var i = 0;
                        i < detail.recentHistory.length && i < 15;
                        i++
                      )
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
                    ],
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

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.record, required this.onTap});

  final HabitOccurrenceRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final colorScheme = Theme.of(context).colorScheme;
    final date = DateFormatting.parseIsoDate(record.occurrenceDate);
    final minutesText = record.actualDurationMinutes != null &&
            record.actualDurationMinutes! > 0
        ? ' • ${DateFormatting.formatMinutesCompact(record.actualDurationMinutes!)}'
        : '';

    final (fg, bg) = switch (record.status) {
      HabitOccurrenceStatus.completed => (
        semantic.success,
        semantic.successContainer,
      ),
      HabitOccurrenceStatus.partial => (
        semantic.warning,
        semantic.warningContainer,
      ),
      HabitOccurrenceStatus.missed => (semantic.error, semantic.errorContainer),
      _ => (colorScheme.onSurfaceVariant, colorScheme.surfaceContainer),
    };

    return ListTile(
      dense: true,
      title: Text(
        DateFormatting.formatShortDate(date),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        '${record.status.label}$minutesText'
        '${record.notes.isNotEmpty ? ' — ${record.notes}' : ''}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppPill(label: record.status.label, foreground: fg, background: bg),
          const SizedBox(width: AppSpacing.xxs),
          Icon(
            Icons.chevron_right_rounded,
            size: AppIconSizes.sm,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
