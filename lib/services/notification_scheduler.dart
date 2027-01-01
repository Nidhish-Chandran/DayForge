import '../models/dashboard_summary.dart';
import '../models/habit_analytics.dart';
import '../models/habit_models.dart';
import '../models/notification_models.dart';
import '../models/task_models.dart';
import 'notification_service.dart';

/// Pure deterministic planner that converts habits, occurrences, pauses, tasks,
/// and preferences into the exact list of future notifications to schedule.
class NotificationPlanBuilder {
  NotificationPlanBuilder._();

  static List<ScheduledNotificationSpec> buildDesiredPlan({
    required DateTime now,
    required NotificationPreferences preferences,
    required List<HabitDefinition> habits,
    required List<HabitOccurrenceRecord> occurrences,
    required Map<int, List<HabitPauseWindow>> pausesByHabit,
    required List<TaskItem> tasks,
    int horizonDays = 14,
  }) {
    if (!preferences.masterEnabled) {
      return const [];
    }

    final specsById = <int, ScheduledNotificationSpec>{};
    final today = DateFormatting.dateOnly(now);

    if (preferences.habitRemindersEnabled) {
      final occStatusByKey = <String, HabitOccurrenceStatus>{
        for (final occ in occurrences)
          '${occ.habitId}::${occ.occurrenceDate}': occ.status,
      };

      for (final habit in habits) {
        if (habit.isArchived ||
            habit.isPaused ||
            !habit.reminderEnabled ||
            habit.reminderHour == null ||
            habit.reminderMinute == null) {
          continue;
        }

        final pauses = pausesByHabit[habit.id] ?? const <HabitPauseWindow>[];
        for (var offset = 0; offset < horizonDays; offset++) {
          final targetDay = DateFormatting.addDays(today, offset);
          if (!HabitScheduleEngine.isScheduledOnDate(
            habit: habit,
            date: targetDay,
            pauseWindows: pauses,
          )) {
            continue;
          }

          final iso = DateFormatting.toIsoDate(targetDay);
          final status = occStatusByKey['${habit.id}::$iso'];
          if (status == HabitOccurrenceStatus.completed ||
              status == HabitOccurrenceStatus.skipped) {
            continue;
          }

          final fireAt = DateTime(
            targetDay.year,
            targetDay.month,
            targetDay.day,
            habit.reminderHour!,
            habit.reminderMinute!,
          );
          if (!fireAt.isAfter(now)) {
            continue;
          }

          final id = NotificationIds.forHabitDate(habit.id, targetDay);
          final title = preferences.hideSensitiveContent
              ? 'DayForge Habit Reminder'
              : habit.title;
          final body = preferences.hideSensitiveContent
              ? 'You have a scheduled habit waiting.'
              : habit.targetDurationMinutes != null &&
                      habit.targetDurationMinutes! > 0
                  ? 'Scheduled habit • ${DateFormatting.formatDuration(habit.targetDurationMinutes)}'
                  : 'Time for your scheduled habit.';
          specsById[id] = ScheduledNotificationSpec(
            id: id,
            channelId: NotificationIds.habitChannelId,
            title: title,
            body: body,
            scheduledAt: fireAt,
            payload: 'habit:${habit.id}:$iso',
          );
        }
      }
    }

    if (preferences.taskRemindersEnabled) {
      for (final task in tasks) {
        if (task.status.isClosed || task.deadline == null) {
          continue;
        }

        final offsetMinutes =
            task.reminderMinutesBefore ?? preferences.defaultTaskReminderMinutes;
        if (offsetMinutes < 0) {
          continue;
        }

        final fireAt = task.deadline!.subtract(Duration(minutes: offsetMinutes));
        // Never re-notify overdue tasks whose reminder already passed.
        if (!fireAt.isAfter(now)) {
          continue;
        }

        final id = NotificationIds.forTask(task.id);
        final timingLabel = offsetMinutes == 0
            ? 'Due now'
            : 'Due in ${DateFormatting.formatMinutesCompact(offsetMinutes)}';
        final title = preferences.hideSensitiveContent
            ? 'DayForge Task Reminder'
            : task.title;
        final body = preferences.hideSensitiveContent
            ? 'You have an upcoming task deadline.'
            : '$timingLabel • ${task.priority.label} priority';
        specsById[id] = ScheduledNotificationSpec(
          id: id,
          channelId: NotificationIds.taskChannelId,
          title: title,
          body: body,
          scheduledAt: fireAt,
          payload: 'task:${task.id}',
        );
      }
    }

    final list = specsById.values.toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return list;
  }
}

/// Reconciles the platform's pending notifications against the desired plan
/// idempotently, avoiding duplicate alarms and cancelling stale ones.
class NotificationReconciler {
  NotificationReconciler(this._backend);

  final NotificationBackend _backend;

  Future<void> reconcile(List<ScheduledNotificationSpec> desired) async {
    final existingIds = await _backend.getPendingIds();
    final desiredIds = desired.map((spec) => spec.id).toSet();

    for (final existingId in existingIds) {
      // Never cancel the live focus completion or test notification during
      // habit/task reminder reconciliation.
      if (existingId == NotificationIds.focusCompletionId ||
          existingId == NotificationIds.testNotificationId) {
        continue;
      }
      if (!desiredIds.contains(existingId)) {
        await _backend.cancel(existingId);
      }
    }

    for (final spec in desired) {
      await _backend.schedule(spec);
    }
  }
}
