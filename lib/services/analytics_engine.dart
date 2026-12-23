import '../models/analytics_models.dart';
import '../models/dashboard_summary.dart';
import '../models/focus_models.dart';
import '../models/habit_analytics.dart';
import '../models/habit_models.dart';
import '../models/task_models.dart';

/// Pure Dart calculation engine for DayForge Insights & Analytics.
///
/// Reuses [HabitScheduleEngine] and [DateFormatting] so all scheduling, pause,
/// skipped, missed, partial, and streak semantics match Phase 2 and Phase 3
/// exactly without any duplicated rules or fake data.
class AnalyticsEngine {
  AnalyticsEngine._();

  static InsightsSnapshot compute({
    required AnalyticsDateRange range,
    required DateTime today,
    required List<HabitDefinition> habits,
    required List<HabitOccurrenceRecord> occurrences,
    required Map<int, List<HabitPauseWindow>> pausesByHabit,
    required List<TaskItem> tasks,
    List<FocusSessionRecord> focusSessions = const [],
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);

    final habitSummary = computeHabitSummary(
      range: range,
      today: normalizedToday,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
    );

    final taskSummary = computeTaskSummary(
      range: range,
      today: normalizedToday,
      tasks: tasks,
    );

    final focusSummary = computeFocusSummary(
      range: range,
      sessions: focusSessions,
      habits: habits,
      tasks: tasks,
    );

    final previousRange = range.previousPeriod();
    final previousHabits = computeHabitSummary(
      range: previousRange,
      today: normalizedToday,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
    );
    final previousTasks = computeTaskSummary(
      range: previousRange,
      today: normalizedToday,
      tasks: tasks,
    );

    final combinedOverview = _computeCombinedOverview(
      today: normalizedToday,
      habitSummary: habitSummary,
      taskSummary: taskSummary,
      previousHabits: previousHabits,
      previousTasks: previousTasks,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
      tasks: tasks,
    );

    final heatmapByDate = computeHeatmap(
      today: normalizedToday,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
      tasks: tasks,
    );

    final observations = _generateObservations(
      range: range,
      habitSummary: habitSummary,
      taskSummary: taskSummary,
      previousTasks: previousTasks,
      combinedOverview: combinedOverview,
    );

    return InsightsSnapshot(
      range: range,
      today: normalizedToday,
      habitSummary: habitSummary,
      taskSummary: taskSummary,
      focusSummary: focusSummary,
      combinedOverview: combinedOverview,
      heatmapByDate: heatmapByDate,
      observations: observations,
    );
  }

  /// Calculates focus-timer metrics strictly from **completed focus** sessions.
  ///
  /// Break sessions, cancelled sessions, interrupted sessions, and running
  /// sessions are excluded. Kept strictly separate from manually logged habit
  /// durations so no time is ever double-counted.
  static FocusAnalyticsSummary computeFocusSummary({
    required AnalyticsDateRange range,
    required List<FocusSessionRecord> sessions,
    required List<HabitDefinition> habits,
    required List<TaskItem> tasks,
  }) {
    final habitNames = {for (final h in habits) h.id: h.title};
    final taskNames = {for (final t in tasks) t.id: t.title};

    final buckets = <String, _MutableFocusBucket>{};
    var cursor = range.start;
    while (!DateFormatting.isAfterDay(cursor, range.end)) {
      buckets[DateFormatting.toIsoDate(cursor)] = _MutableFocusBucket(
        date: cursor,
      );
      cursor = DateFormatting.addDays(cursor, 1);
    }

    var totalSeconds = 0;
    var completedCount = 0;
    final secondsByHabit = <String, int>{};
    final secondsByTask = <String, int>{};

    for (final session in sessions) {
      if (session.sessionType != FocusSessionType.focus ||
          session.status != FocusSessionStatus.completed) {
        continue;
      }
      final dayIso = DateFormatting.toIsoDate(session.startTimestamp);
      if (!range.containsIso(dayIso)) {
        continue;
      }
      final seconds = session.actualFocusedSeconds;
      if (seconds <= 0) {
        continue;
      }

      completedCount++;
      totalSeconds += seconds;
      buckets[dayIso]?.seconds += seconds;
      buckets[dayIso]?.count++;

      if (session.linkedHabitId != null) {
        final label = session.linkedHabitTitle ??
            habitNames[session.linkedHabitId!] ??
            'Habit #${session.linkedHabitId}';
        secondsByHabit[label] = (secondsByHabit[label] ?? 0) + seconds;
      }
      if (session.linkedTaskId != null) {
        final label = session.linkedTaskTitle ??
            taskNames[session.linkedTaskId!] ??
            'Task #${session.linkedTaskId}';
        secondsByTask[label] = (secondsByTask[label] ?? 0) + seconds;
      }
    }

    final dailyPoints = buckets.values
        .map(
          (b) => DailyFocusPoint(
            date: b.date,
            focusedMinutes: (b.seconds / 60).round(),
            completedSessions: b.count,
          ),
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    return FocusAnalyticsSummary(
      totalFocusedMinutes: (totalSeconds / 60).round(),
      completedSessionCount: completedCount,
      dailyPoints: dailyPoints,
      minutesByHabit: {
        for (final entry in secondsByHabit.entries)
          entry.key: (entry.value / 60).round(),
      },
      minutesByTask: {
        for (final entry in secondsByTask.entries)
          entry.key: (entry.value / 60).round(),
      },
    );
  }

  /// Calculates habit metrics, per-habit comparison, daily trend, and weekday
  /// consistency strictly over scheduled, active, non-paused occurrences.
  static HabitAnalyticsSummary computeHabitSummary({
    required AnalyticsDateRange range,
    required DateTime today,
    required List<HabitDefinition> habits,
    required List<HabitOccurrenceRecord> occurrences,
    required Map<int, List<HabitPauseWindow>> pausesByHabit,
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);
    final todayIso = DateFormatting.toIsoDate(normalizedToday);
    final effectiveEnd = DateFormatting.isAfterDay(range.end, normalizedToday)
        ? normalizedToday
        : range.end;

    final occByHabitDate = <int, Map<String, HabitOccurrenceRecord>>{};
    final occListByHabit = <int, List<HabitOccurrenceRecord>>{};
    for (final occ in occurrences) {
      occByHabitDate.putIfAbsent(occ.habitId, () => {})[occ.occurrenceDate] =
          occ;
      occListByHabit.putIfAbsent(occ.habitId, () => []).add(occ);
    }

    final dailyBuckets = <String, _MutableHabitBucket>{};
    var cursor = range.start;
    while (!DateFormatting.isAfterDay(cursor, range.end)) {
      dailyBuckets[DateFormatting.toIsoDate(cursor)] = _MutableHabitBucket(
        date: cursor,
      );
      cursor = DateFormatting.addDays(cursor, 1);
    }

    final weekdayCompleted = <int, int>{};
    final weekdayDenom = <int, int>{};

    var totalScheduled = 0;
    var totalCompleted = 0;
    var totalPartial = 0;
    var totalSkipped = 0;
    var totalMissed = 0;
    var totalPending = 0;
    var totalActualMinutes = 0;
    var bestCurrentStreak = 0;
    var bestEverStreak = 0;

    final breakdown = <HabitConsistencyItem>[];

    for (final habit in habits) {
      final pauses = pausesByHabit[habit.id] ?? const <HabitPauseWindow>[];
      final habitOccMap = occByHabitDate[habit.id] ?? const {};
      final habitOccList = occListByHabit[habit.id] ?? const [];

      final scheduledDates = DateFormatting.isAfterDay(range.start, effectiveEnd)
          ? const <DateTime>[]
          : HabitScheduleEngine.scheduledDatesInRange(
              habit: habit,
              from: range.start,
              to: effectiveEnd,
              pauseWindows: pauses,
              ignoreArchived: habit.isArchived ? false : true,
            );

      var hScheduled = 0;
      var hCompleted = 0;
      var hPartial = 0;
      var hSkipped = 0;
      var hMissed = 0;
      var hPendingToday = 0;
      var hActualMinutes = 0;

      for (final date in scheduledDates) {
        final iso = DateFormatting.toIsoDate(date);
        final isToday = iso == todayIso;
        final record = habitOccMap[iso];
        final bucket = dailyBuckets[iso];
        final status = record?.status ??
            (isToday
                ? HabitOccurrenceStatus.pending
                : HabitOccurrenceStatus.missed);
        final minutes = record?.actualDurationMinutes ?? 0;

        hScheduled++;
        totalScheduled++;
        hActualMinutes += minutes;
        totalActualMinutes += minutes;
        bucket?.scheduled++;
        bucket?.actualMinutes += minutes;

        switch (status) {
          case HabitOccurrenceStatus.completed:
            hCompleted++;
            totalCompleted++;
            bucket?.completed++;
            weekdayCompleted[date.weekday] =
                (weekdayCompleted[date.weekday] ?? 0) + 1;
            weekdayDenom[date.weekday] = (weekdayDenom[date.weekday] ?? 0) + 1;
            break;
          case HabitOccurrenceStatus.partial:
            hPartial++;
            totalPartial++;
            bucket?.partial++;
            weekdayDenom[date.weekday] = (weekdayDenom[date.weekday] ?? 0) + 1;
            break;
          case HabitOccurrenceStatus.skipped:
            hSkipped++;
            totalSkipped++;
            bucket?.skipped++;
            break;
          case HabitOccurrenceStatus.missed:
            hMissed++;
            totalMissed++;
            bucket?.missed++;
            weekdayDenom[date.weekday] = (weekdayDenom[date.weekday] ?? 0) + 1;
            break;
          case HabitOccurrenceStatus.pending:
            if (isToday) {
              hPendingToday++;
              totalPending++;
              bucket?.pending++;
            } else {
              hMissed++;
              totalMissed++;
              bucket?.missed++;
              weekdayDenom[date.weekday] =
                  (weekdayDenom[date.weekday] ?? 0) + 1;
            }
            break;
        }
      }

      // Include minutes recorded on manually logged occurrences inside range
      // that weren't already counted above.
      final scheduledSet = scheduledDates.map(DateFormatting.toIsoDate).toSet();
      for (final record in habitOccList) {
        if (range.containsIso(record.occurrenceDate) &&
            !scheduledSet.contains(record.occurrenceDate) &&
            record.actualDurationMinutes != null &&
            record.actualDurationMinutes! > 0) {
          final mins = record.actualDurationMinutes!;
          hActualMinutes += mins;
          totalActualMinutes += mins;
          dailyBuckets[record.occurrenceDate]?.actualMinutes += mins;
        }
      }

      final streakStats = HabitScheduleEngine.computeStats(
        habit: habit,
        occurrences: habitOccList,
        pauseWindows: pauses,
        today: normalizedToday,
      );
      if (!habit.isArchived && streakStats.currentStreak > bestCurrentStreak) {
        bestCurrentStreak = streakStats.currentStreak;
      }
      if (streakStats.bestStreak > bestEverStreak) {
        bestEverStreak = streakStats.bestStreak;
      }

      if (!habit.isArchived || hScheduled > 0 || hActualMinutes > 0) {
        breakdown.add(
          HabitConsistencyItem(
            habitId: habit.id,
            title: habit.title,
            categoryName: habit.categoryName,
            scheduled: hScheduled,
            completed: hCompleted,
            partial: hPartial,
            skipped: hSkipped,
            missed: hMissed,
            pendingToday: hPendingToday,
            totalActualMinutes: hActualMinutes,
            currentStreak: streakStats.currentStreak,
            bestStreak: streakStats.bestStreak,
          ),
        );
      }
    }

    breakdown.sort((a, b) {
      final aPct = a.completionPercent ?? -1;
      final bPct = b.completionPercent ?? -1;
      final cmp = bPct.compareTo(aPct);
      if (cmp != 0) return cmp;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

    final ranked = breakdown
        .where((item) => item.applicableDenominator > 0)
        .toList();
    final mostConsistent = ranked.isNotEmpty ? ranked.first : null;
    final leastConsistent = ranked.length >= 2 ? ranked.last : null;

    final dailyPoints = dailyBuckets.values
        .map(
          (b) => DailyHabitPoint(
            date: b.date,
            scheduled: b.scheduled,
            completed: b.completed,
            partial: b.partial,
            skipped: b.skipped,
            missed: b.missed,
            pending: b.pending,
            actualMinutes: b.actualMinutes,
          ),
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final scheduledDayCount = dailyPoints.where((d) => d.scheduled > 0).length;

    final weekdayRates = <int, double>{};
    for (final entry in weekdayDenom.entries) {
      if (entry.value > 0) {
        weekdayRates[entry.key] =
            ((weekdayCompleted[entry.key] ?? 0) / entry.value) * 100.0;
      }
    }

    return HabitAnalyticsSummary(
      totalScheduled: totalScheduled,
      completed: totalCompleted,
      partial: totalPartial,
      skipped: totalSkipped,
      missed: totalMissed,
      pending: totalPending,
      totalActualMinutes: totalActualMinutes,
      scheduledDayCount: scheduledDayCount,
      bestCurrentStreak: bestCurrentStreak,
      bestEverStreak: bestEverStreak,
      mostConsistentHabit: mostConsistent,
      leastConsistentHabit: leastConsistent,
      habitBreakdown: breakdown,
      dailyPoints: dailyPoints,
      weekdayRates: weekdayRates,
    );
  }

  /// Calculates task metrics distinguishing created date, assigned date, and
  /// completion date. Cancelled tasks are never counted as completed or in the
  /// completion percentage denominator.
  static TaskAnalyticsSummary computeTaskSummary({
    required AnalyticsDateRange range,
    required DateTime today,
    required List<TaskItem> tasks,
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);
    final todayIso = DateFormatting.toIsoDate(normalizedToday);

    final dailyBuckets = <String, _MutableTaskBucket>{};
    var cursor = range.start;
    while (!DateFormatting.isAfterDay(cursor, range.end)) {
      dailyBuckets[DateFormatting.toIsoDate(cursor)] = _MutableTaskBucket(
        date: cursor,
      );
      cursor = DateFormatting.addDays(cursor, 1);
    }

    var createdInPeriod = 0;
    var completedInPeriod = 0;
    var assignedNonCancelled = 0;
    var completedAmongAssigned = 0;
    var pendingInPeriod = 0;
    var inProgressInPeriod = 0;
    var cancelledInPeriod = 0;
    var overdueCount = 0;
    var totalEstimatedMinutes = 0;
    var estimatedTaskCount = 0;

    final priorityCounts = <TaskPriority, int>{
      for (final priority in TaskPriority.values) priority: 0,
    };
    final completedByCategory = <String, int>{};

    for (final task in tasks) {
      // Overdue check across all open tasks strictly before today.
      if (task.status.isOpen && task.scheduledDate.compareTo(todayIso) < 0) {
        overdueCount++;
      }

      // Created-date reporting.
      final createdIso = DateFormatting.toIsoDate(task.createdAt);
      if (range.containsIso(createdIso)) {
        createdInPeriod++;
        dailyBuckets[createdIso]?.createdCount++;
      }

      // Completion-date reporting (only genuinely completed tasks).
      if (task.status == TaskStatus.completed) {
        final doneDate = task.completedAt ?? task.updatedAt;
        final doneIso = DateFormatting.toIsoDate(doneDate);
        if (range.containsIso(doneIso)) {
          completedInPeriod++;
          dailyBuckets[doneIso]?.completedCount++;
          final label = task.categoryName ?? 'Uncategorized';
          completedByCategory[label] = (completedByCategory[label] ?? 0) + 1;
        }
      }

      // Assigned-date reporting (`scheduledDate`).
      if (range.containsIso(task.scheduledDate)) {
        final bucket = dailyBuckets[task.scheduledDate];
        switch (task.status) {
          case TaskStatus.pending:
            assignedNonCancelled++;
            pendingInPeriod++;
            bucket?.pendingAssignedCount++;
            priorityCounts[task.priority] =
                (priorityCounts[task.priority] ?? 0) + 1;
            break;
          case TaskStatus.inProgress:
            assignedNonCancelled++;
            inProgressInPeriod++;
            bucket?.inProgressAssignedCount++;
            priorityCounts[task.priority] =
                (priorityCounts[task.priority] ?? 0) + 1;
            break;
          case TaskStatus.completed:
            assignedNonCancelled++;
            completedAmongAssigned++;
            priorityCounts[task.priority] =
                (priorityCounts[task.priority] ?? 0) + 1;
            break;
          case TaskStatus.cancelled:
            cancelledInPeriod++;
            bucket?.cancelledAssignedCount++;
            break;
        }

        if (task.status != TaskStatus.cancelled &&
            task.estimatedDurationMinutes != null &&
            task.estimatedDurationMinutes! > 0) {
          totalEstimatedMinutes += task.estimatedDurationMinutes!;
          estimatedTaskCount++;
          bucket?.estimatedMinutes += task.estimatedDurationMinutes!;
        }
      }
    }

    final dailyPoints = dailyBuckets.values
        .map(
          (b) => DailyTaskPoint(
            date: b.date,
            createdCount: b.createdCount,
            completedCount: b.completedCount,
            pendingAssignedCount: b.pendingAssignedCount,
            inProgressAssignedCount: b.inProgressAssignedCount,
            cancelledAssignedCount: b.cancelledAssignedCount,
            estimatedMinutes: b.estimatedMinutes,
          ),
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    return TaskAnalyticsSummary(
      createdInPeriod: createdInPeriod,
      completedInPeriod: completedInPeriod,
      assignedInPeriod: assignedNonCancelled,
      completedAmongAssigned: completedAmongAssigned,
      pendingInPeriod: pendingInPeriod,
      inProgressInPeriod: inProgressInPeriod,
      cancelledInPeriod: cancelledInPeriod,
      overdueCount: overdueCount,
      totalEstimatedMinutes: totalEstimatedMinutes,
      estimatedTaskCount: estimatedTaskCount,
      priorityCounts: priorityCounts,
      completedByCategory: completedByCategory,
      dailyPoints: dailyPoints,
    );
  }

  /// Generates daily activity records for the last 12 months ending on [today].
  static Map<String, HeatmapDayActivity> computeHeatmap({
    required DateTime today,
    required List<HabitDefinition> habits,
    required List<HabitOccurrenceRecord> occurrences,
    required Map<int, List<HabitPauseWindow>> pausesByHabit,
    required List<TaskItem> tasks,
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);
    final start = DateFormatting.addDays(normalizedToday, -364);
    final todayIso = DateFormatting.toIsoDate(normalizedToday);

    final occByDate = <String, Map<int, HabitOccurrenceRecord>>{};
    for (final occ in occurrences) {
      occByDate.putIfAbsent(occ.occurrenceDate, () => {})[occ.habitId] = occ;
    }

    final completedTasksByDate = <String, int>{};
    for (final task in tasks) {
      if (task.status == TaskStatus.completed) {
        final doneIso = DateFormatting.toIsoDate(
          task.completedAt ?? task.updatedAt,
        );
        completedTasksByDate[doneIso] =
            (completedTasksByDate[doneIso] ?? 0) + 1;
      }
    }

    final map = <String, HeatmapDayActivity>{};
    var cursor = start;
    while (!DateFormatting.isAfterDay(cursor, normalizedToday)) {
      final iso = DateFormatting.toIsoDate(cursor);
      final isToday = iso == todayIso;
      final dayOccurrences = occByDate[iso] ?? const {};

      var scheduled = 0;
      var completed = 0;
      var partial = 0;
      var skipped = 0;
      var missed = 0;
      var pending = 0;

      for (final habit in habits) {
        final pauses = pausesByHabit[habit.id] ?? const <HabitPauseWindow>[];
        final isScheduled = HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: cursor,
          pauseWindows: pauses,
          ignoreArchived: false,
        );
        final record = dayOccurrences[habit.id];
        if (!isScheduled && record == null) {
          continue;
        }
        if (isScheduled) {
          scheduled++;
        }
        final status = record?.status ??
            (isToday
                ? HabitOccurrenceStatus.pending
                : HabitOccurrenceStatus.missed);
        switch (status) {
          case HabitOccurrenceStatus.completed:
            completed++;
            break;
          case HabitOccurrenceStatus.partial:
            partial++;
            break;
          case HabitOccurrenceStatus.skipped:
            skipped++;
            break;
          case HabitOccurrenceStatus.missed:
            missed++;
            break;
          case HabitOccurrenceStatus.pending:
            if (isToday) {
              pending++;
            } else {
              missed++;
            }
            break;
        }
      }

      map[iso] = HeatmapDayActivity(
        date: cursor,
        scheduledHabits: scheduled,
        completedHabits: completed,
        partialHabits: partial,
        skippedHabits: skipped,
        missedHabits: missed,
        pendingHabits: pending,
        completedTasks: completedTasksByDate[iso] ?? 0,
        isPastOrToday: true,
        isToday: isToday,
      );

      cursor = DateFormatting.addDays(cursor, 1);
    }

    return map;
  }

  static CombinedOverviewSummary _computeCombinedOverview({
    required DateTime today,
    required HabitAnalyticsSummary habitSummary,
    required TaskAnalyticsSummary taskSummary,
    required HabitAnalyticsSummary previousHabits,
    required TaskAnalyticsSummary previousTasks,
    required List<HabitDefinition> habits,
    required List<HabitOccurrenceRecord> occurrences,
    required Map<int, List<HabitPauseWindow>> pausesByHabit,
    required List<TaskItem> tasks,
  }) {
    final todayRange = AnalyticsDateRange(start: today, end: today);
    final todayHabits = computeHabitSummary(
      range: todayRange,
      today: today,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
    );
    final todayTasks = computeTaskSummary(
      range: todayRange,
      today: today,
      tasks: tasks,
    );

    final weekRange = AnalyticsDateRange(
      start: DateFormatting.addDays(today, -6),
      end: today,
    );
    final weekHabits = computeHabitSummary(
      range: weekRange,
      today: today,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
    );

    final currentCombinedRate = _combinedRate(habitSummary, taskSummary);
    final previousCombinedRate = _combinedRate(previousHabits, previousTasks);

    final hasCurrent =
        habitSummary.applicableDenominator > 0 ||
        taskSummary.assignedInPeriod > 0;
    final hasPrevious =
        previousHabits.applicableDenominator > 0 ||
        previousTasks.assignedInPeriod > 0;

    double? delta;
    TrendDirection direction;
    if (!hasCurrent || !hasPrevious || currentCombinedRate == null || previousCombinedRate == null) {
      direction = TrendDirection.insufficientData;
    } else {
      delta = currentCombinedRate - previousCombinedRate;
      if (delta >= 3.0) {
        direction = TrendDirection.improving;
      } else if (delta <= -3.0) {
        direction = TrendDirection.declining;
      } else {
        direction = TrendDirection.stable;
      }
    }

    return CombinedOverviewSummary(
      overallProductivityPercent: currentCombinedRate,
      habitsCompletedToday: todayHabits.completed,
      habitsScheduledToday: todayHabits.totalScheduled,
      tasksCompletedToday: todayTasks.completedAmongAssigned,
      tasksScheduledToday: todayTasks.assignedInPeriod,
      totalActualHabitMinutes: habitSummary.totalActualMinutes,
      totalEstimatedTaskMinutes: taskSummary.totalEstimatedMinutes,
      weeklyHabitConsistencyPercent: weekHabits.completionPercent,
      periodComparison: PeriodComparison(
        currentRate: currentCombinedRate,
        previousRate: previousCombinedRate,
        deltaPoints: delta,
        direction: direction,
        hasCurrentData: hasCurrent,
        hasPreviousData: hasPrevious,
      ),
    );
  }

  static double? _combinedRate(
    HabitAnalyticsSummary habits,
    TaskAnalyticsSummary tasks,
  ) {
    final totalDenom = habits.applicableDenominator + tasks.assignedInPeriod;
    if (totalDenom == 0) {
      return null;
    }
    final totalCompleted = habits.completed + tasks.completedAmongAssigned;
    return (totalCompleted / totalDenom) * 100.0;
  }

  static List<ObservationItem> _generateObservations({
    required AnalyticsDateRange range,
    required HabitAnalyticsSummary habitSummary,
    required TaskAnalyticsSummary taskSummary,
    required TaskAnalyticsSummary previousTasks,
    required CombinedOverviewSummary combinedOverview,
  }) {
    final items = <ObservationItem>[];

    if (habitSummary.completionPercent != null &&
        habitSummary.applicableDenominator > 0) {
      items.add(
        ObservationItem(
          text:
              'You completed ${habitSummary.completionPercent!.round()}% of '
              'applicable scheduled habits in this period '
              '(${habitSummary.completed}/${habitSummary.applicableDenominator}).',
        ),
      );
    }

    final bestHabit = habitSummary.mostConsistentHabit;
    if (bestHabit != null && bestHabit.completionPercent != null) {
      items.add(
        ObservationItem(
          text:
              '${bestHabit.title} was your most consistent habit at '
              '${bestHabit.completionPercent!.round()}%.',
        ),
      );
    }

    if (habitSummary.totalActualMinutes > 0) {
      items.add(
        ObservationItem(
          text:
              'You logged '
              '${DateFormatting.formatMinutesCompact(habitSummary.totalActualMinutes)} '
              'on habit activities during this period.',
        ),
      );
    }

    if (previousTasks.completedInPeriod > 0 ||
        taskSummary.completedInPeriod > 0) {
      if (previousTasks.completedInPeriod > 0) {
        if (taskSummary.completedInPeriod > previousTasks.completedInPeriod) {
          items.add(
            ObservationItem(
              text:
                  'You completed more tasks (${taskSummary.completedInPeriod}) '
                  'than in the previous period (${previousTasks.completedInPeriod}).',
            ),
          );
        } else if (taskSummary.completedInPeriod <
            previousTasks.completedInPeriod) {
          items.add(
            ObservationItem(
              text:
                  'You completed ${taskSummary.completedInPeriod} tasks '
                  'compared to ${previousTasks.completedInPeriod} in the '
                  'previous period.',
            ),
          );
        }
      } else {
        items.add(
          ObservationItem(
            text:
                'You completed ${taskSummary.completedInPeriod} task(s) in '
                'this period.',
          ),
        );
      }
    }

    if (habitSummary.weekdayRates.length >= 2) {
      final bestDayEntry = habitSummary.weekdayRates.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      if (bestDayEntry.value > 0) {
        items.add(
          ObservationItem(
            text:
                'Your habit consistency was highest on '
                '${_fullWeekdayName(bestDayEntry.key)} '
                '(${bestDayEntry.value.round()}%).',
          ),
        );
      }
    }

    if (taskSummary.overdueCount > 0) {
      items.add(
        ObservationItem(
          text:
              'You currently have ${taskSummary.overdueCount} overdue '
              'task(s) waiting to be completed or rescheduled.',
        ),
      );
    }

    if (items.isEmpty) {
      items.add(
        const ObservationItem(
          text:
              'Not enough activity recorded yet for this range. Complete '
              'scheduled habits or tasks to unlock local insights.',
        ),
      );
    }

    return items;
  }

  static String _fullWeekdayName(int isoWeekday) {
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[isoWeekday - 1];
  }
}

class _MutableHabitBucket {
  _MutableHabitBucket({required this.date});

  final DateTime date;
  int scheduled = 0;
  int completed = 0;
  int partial = 0;
  int skipped = 0;
  int missed = 0;
  int pending = 0;
  int actualMinutes = 0;
}

class _MutableTaskBucket {
  _MutableTaskBucket({required this.date});

  final DateTime date;
  int createdCount = 0;
  int completedCount = 0;
  int pendingAssignedCount = 0;
  int inProgressAssignedCount = 0;
  int cancelledAssignedCount = 0;
  int estimatedMinutes = 0;
}

class _MutableFocusBucket {
  _MutableFocusBucket({required this.date});

  final DateTime date;
  int seconds = 0;
  int count = 0;
}
