import 'dashboard_summary.dart';
import 'habit_models.dart';

/// Pure Dart scheduling, rollover, and streak calculation helpers for habits.
///
/// Streak rules (evaluated strictly on **scheduled, non-paused** dates):
/// - `completed`: increments the streak (+1) and counts as a full completion.
/// - `skipped`: neutral — preserves the current streak without incrementing.
/// - `partial`: never counts as a full completion; resets the streak once the
///   day ends (on `today`, still leaves the user time to finish without losing
///   their streak yet).
/// - `missed`: resets the streak to 0.
/// - `pending` on `today`: does not break the streak yet.
/// - `pending` on past scheduled dates (strictly before `today`): treated as
///   `missed` and resets the streak to 0.
/// - Unscheduled weekdays, dates outside `[startDate, endDate]`, and paused
///   intervals are excluded completely from streak evaluation.
class HabitScheduleEngine {
  HabitScheduleEngine._();

  /// Returns `true` if [date] falls inside `[habit.startDate, habit.endDate]`.
  static bool isWithinActivePeriod(HabitDefinition habit, DateTime date) {
    final isoDate = DateFormatting.toIsoDate(date);
    if (isoDate.compareTo(habit.startDate) < 0) {
      return false;
    }
    if (habit.endDate != null && isoDate.compareTo(habit.endDate!) > 0) {
      return false;
    }
    return true;
  }

  /// Returns `true` if [date]'s weekday matches the habit recurrence rule.
  static bool matchesFrequency(HabitDefinition habit, DateTime date) {
    final weekday = DateFormatting.dateOnly(date).weekday;
    switch (habit.scheduleType) {
      case HabitScheduleType.daily:
        return true;
      case HabitScheduleType.weekdays:
        return weekday >= DateTime.monday && weekday <= DateTime.friday;
      case HabitScheduleType.weekends:
        return weekday == DateTime.saturday || weekday == DateTime.sunday;
      case HabitScheduleType.custom:
        return habit.customWeekdays.contains(weekday);
    }
  }

  /// Returns `true` if [date] is covered by any recorded pause interval.
  static bool isPausedOnDate(
    List<HabitPauseWindow> pauseWindows,
    DateTime date,
  ) {
    final isoDate = DateFormatting.toIsoDate(date);
    for (final window in pauseWindows) {
      if (window.containsDate(isoDate)) {
        return true;
      }
    }
    return false;
  }

  /// Returns `true` if [habit] should generate an occurrence on [date].
  static bool isScheduledOnDate({
    required HabitDefinition habit,
    required DateTime date,
    required List<HabitPauseWindow> pauseWindows,
    bool ignoreArchived = false,
  }) {
    if (!ignoreArchived && habit.isArchived) {
      return false;
    }
    if (!isWithinActivePeriod(habit, date)) {
      return false;
    }
    if (!matchesFrequency(habit, date)) {
      return false;
    }
    if (isPausedOnDate(pauseWindows, date)) {
      return false;
    }
    return true;
  }

  /// Returns all local calendar dates from [habit.startDate] through
  /// `min(upToDate, habit.endDate)` where the habit is scheduled and not paused.
  static List<DateTime> scheduledDatesInRange({
    required HabitDefinition habit,
    required DateTime from,
    required DateTime to,
    required List<HabitPauseWindow> pauseWindows,
    bool ignoreArchived = true,
  }) {
    final startBound = DateFormatting.parseIsoDate(habit.startDate);
    final effectiveFrom = DateFormatting.isBeforeDay(from, startBound)
        ? startBound
        : DateFormatting.dateOnly(from);

    final endBound = habit.endDate != null
        ? DateFormatting.parseIsoDate(habit.endDate!)
        : DateFormatting.dateOnly(to);
    final effectiveTo = DateFormatting.isAfterDay(to, endBound)
        ? endBound
        : DateFormatting.dateOnly(to);

    if (DateFormatting.isAfterDay(effectiveFrom, effectiveTo)) {
      return const [];
    }

    final result = <DateTime>[];
    var cursor = effectiveFrom;
    while (!DateFormatting.isAfterDay(cursor, effectiveTo)) {
      if (isScheduledOnDate(
        habit: habit,
        date: cursor,
        pauseWindows: pauseWindows,
        ignoreArchived: ignoreArchived,
      )) {
        result.add(cursor);
      }
      cursor = DateFormatting.addDays(cursor, 1);
    }
    return result;
  }

  /// Computes completion ratio clamped cleanly for progress indicators.
  static double calculateCompletionRatio({
    required HabitOccurrenceStatus status,
    required int? actualMinutes,
    required int? targetMinutes,
  }) {
    if (status == HabitOccurrenceStatus.completed) {
      return 1.0;
    }
    if (status == HabitOccurrenceStatus.partial) {
      if (targetMinutes != null && targetMinutes > 0 && actualMinutes != null) {
        return (actualMinutes / targetMinutes).clamp(0.0, 0.99);
      }
      return 0.5;
    }
    return 0.0;
  }

  /// Calculates current streak, best streak, and totals from scheduled dates
  /// strictly up to [today] (inclusive).
  static HabitStreakSummary computeStats({
    required HabitDefinition habit,
    required List<HabitOccurrenceRecord> occurrences,
    required List<HabitPauseWindow> pauseWindows,
    required DateTime today,
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);
    final startDate = DateFormatting.parseIsoDate(habit.startDate);
    final todayIso = DateFormatting.toIsoDate(normalizedToday);

    final byDate = <String, HabitOccurrenceRecord>{
      for (final record in occurrences) record.occurrenceDate: record,
    };

    final scheduledDates = scheduledDatesInRange(
      habit: habit,
      from: startDate,
      to: normalizedToday,
      pauseWindows: pauseWindows,
      ignoreArchived: true,
    );

    var runningStreak = 0;
    var bestStreak = 0;
    var completedDays = 0;
    var partialDays = 0;
    var skippedDays = 0;
    var missedDays = 0;
    var totalActualMinutes = 0;

    for (final date in scheduledDates) {
      final iso = DateFormatting.toIsoDate(date);
      final record = byDate[iso];
      final isToday = iso == todayIso;
      final status = record?.status ??
          (isToday
              ? HabitOccurrenceStatus.pending
              : HabitOccurrenceStatus.missed);

      switch (status) {
        case HabitOccurrenceStatus.completed:
          completedDays++;
          runningStreak++;
          if (runningStreak > bestStreak) {
            bestStreak = runningStreak;
          }
          totalActualMinutes += record?.actualDurationMinutes ?? 0;
          break;
        case HabitOccurrenceStatus.skipped:
          skippedDays++;
          totalActualMinutes += record?.actualDurationMinutes ?? 0;
          // Skipped preserves streak without incrementing it.
          break;
        case HabitOccurrenceStatus.partial:
          partialDays++;
          totalActualMinutes += record?.actualDurationMinutes ?? 0;
          // Partial is never a full completion; once the day has ended, it
          // breaks the full-completion streak.
          if (!isToday) {
            runningStreak = 0;
          }
          break;
        case HabitOccurrenceStatus.missed:
          missedDays++;
          runningStreak = 0;
          break;
        case HabitOccurrenceStatus.pending:
          if (!isToday) {
            missedDays++;
            runningStreak = 0;
          }
          break;
      }
    }

    // Also include any tracked minutes on manually logged extra dates.
    final scheduledSet = scheduledDates.map(DateFormatting.toIsoDate).toSet();
    for (final record in occurrences) {
      if (!scheduledSet.contains(record.occurrenceDate) &&
          record.actualDurationMinutes != null) {
        totalActualMinutes += record.actualDurationMinutes!;
      }
    }

    return HabitStreakSummary(
      currentStreak: runningStreak,
      bestStreak: bestStreak,
      totalCompletedDays: completedDays,
      totalPartialDays: partialDays,
      totalSkippedDays: skippedDays,
      totalMissedDays: missedDays,
      totalActualMinutes: totalActualMinutes,
    );
  }
}
