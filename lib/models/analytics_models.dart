import 'dashboard_summary.dart';
import 'focus_models.dart';
import 'task_models.dart';

/// Preset date-range filters displayed at the top of the Insights screen.
enum AnalyticsRangePreset {
  last7Days(label: '7D', title: 'Last 7 days'),
  last30Days(label: '30D', title: 'Last 30 days'),
  thisMonth(label: 'Month', title: 'This month'),
  last3Months(label: '3M', title: 'Last 3 months'),
  thisYear(label: 'Year', title: 'This year'),
  custom(label: 'Custom', title: 'Custom range');

  const AnalyticsRangePreset({required this.label, required this.title});

  final String label;
  final String title;
}

/// Inclusive local calendar date range `[start, end]`.
class AnalyticsDateRange {
  AnalyticsDateRange({required DateTime start, required DateTime end})
    : start = DateFormatting.dateOnly(start),
      end = DateFormatting.dateOnly(end) {
    if (DateFormatting.isAfterDay(this.start, this.end)) {
      throw ArgumentError('Start date cannot be after end date.');
    }
  }

  final DateTime start;
  final DateTime end;

  int get dayCount => DateFormatting.daysBetween(start, end) + 1;

  String get startIso => DateFormatting.toIsoDate(start);
  String get endIso => DateFormatting.toIsoDate(end);

  String get displayLabel {
    if (DateFormatting.isSameDay(start, end)) {
      return DateFormatting.formatShortDate(start);
    }
    return '${DateFormatting.formatShortDate(start)} – '
        '${DateFormatting.formatShortDate(end)}';
  }

  bool contains(DateTime date) {
    final iso = DateFormatting.toIsoDate(date);
    return iso.compareTo(startIso) >= 0 && iso.compareTo(endIso) <= 0;
  }

  bool containsIso(String isoDate) {
    return isoDate.compareTo(startIso) >= 0 && isoDate.compareTo(endIso) <= 0;
  }

  AnalyticsDateRange previousPeriod() {
    final prevEnd = DateFormatting.addDays(start, -1);
    final prevStart = DateFormatting.addDays(prevEnd, -(dayCount - 1));
    return AnalyticsDateRange(start: prevStart, end: prevEnd);
  }

  static AnalyticsDateRange resolvePreset({
    required AnalyticsRangePreset preset,
    required DateTime today,
    AnalyticsDateRange? customRange,
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);
    switch (preset) {
      case AnalyticsRangePreset.last7Days:
        return AnalyticsDateRange(
          start: DateFormatting.addDays(normalizedToday, -6),
          end: normalizedToday,
        );
      case AnalyticsRangePreset.last30Days:
        return AnalyticsDateRange(
          start: DateFormatting.addDays(normalizedToday, -29),
          end: normalizedToday,
        );
      case AnalyticsRangePreset.thisMonth:
        return AnalyticsDateRange(
          start: DateTime(normalizedToday.year, normalizedToday.month, 1),
          end: normalizedToday,
        );
      case AnalyticsRangePreset.last3Months:
        return AnalyticsDateRange(
          start: DateFormatting.addDays(normalizedToday, -89),
          end: normalizedToday,
        );
      case AnalyticsRangePreset.thisYear:
        return AnalyticsDateRange(
          start: DateTime(normalizedToday.year, 1, 1),
          end: normalizedToday,
        );
      case AnalyticsRangePreset.custom:
        if (customRange != null) {
          return customRange;
        }
        return AnalyticsDateRange(
          start: DateFormatting.addDays(normalizedToday, -29),
          end: normalizedToday,
        );
    }
  }
}

/// Direction indicator used for period-over-period comparisons.
enum TrendDirection {
  improving(label: 'Improving'),
  declining(label: 'Declining'),
  stable(label: 'Stable'),
  insufficientData(label: 'Not enough data');

  const TrendDirection({required this.label});

  final String label;
}

class PeriodComparison {
  const PeriodComparison({
    required this.currentRate,
    required this.previousRate,
    required this.deltaPoints,
    required this.direction,
    required this.hasCurrentData,
    required this.hasPreviousData,
  });

  final double? currentRate;
  final double? previousRate;
  final double? deltaPoints;
  final TrendDirection direction;
  final bool hasCurrentData;
  final bool hasPreviousData;
}

/// Single day data point for habit trend and time investment charts.
class DailyHabitPoint {
  const DailyHabitPoint({
    required this.date,
    required this.scheduled,
    required this.completed,
    required this.partial,
    required this.skipped,
    required this.missed,
    required this.pending,
    required this.actualMinutes,
  });

  final DateTime date;
  final int scheduled;
  final int completed;
  final int partial;
  final int skipped;
  final int missed;
  final int pending;
  final int actualMinutes;

  int get applicableDenominator => completed + partial + missed;

  /// `null` when there are no applicable occurrences on this date.
  double? get completionPercent => applicableDenominator == 0
      ? null
      : (completed / applicableDenominator) * 100.0;
}

/// Per-habit analytics row for habit-by-habit consistency comparison.
class HabitConsistencyItem {
  const HabitConsistencyItem({
    required this.habitId,
    required this.title,
    this.categoryName,
    required this.scheduled,
    required this.completed,
    required this.partial,
    required this.skipped,
    required this.missed,
    required this.pendingToday,
    required this.totalActualMinutes,
    required this.currentStreak,
    required this.bestStreak,
  });

  final int habitId;
  final String title;
  final String? categoryName;
  final int scheduled;
  final int completed;
  final int partial;
  final int skipped;
  final int missed;
  final int pendingToday;
  final int totalActualMinutes;
  final int currentStreak;
  final int bestStreak;

  int get applicableDenominator => completed + partial + missed;

  double? get completionPercent => applicableDenominator == 0
      ? null
      : (completed / applicableDenominator) * 100.0;
}

/// Aggregated habit metrics and chart series for the selected date range.
class HabitAnalyticsSummary {
  const HabitAnalyticsSummary({
    required this.totalScheduled,
    required this.completed,
    required this.partial,
    required this.skipped,
    required this.missed,
    required this.pending,
    required this.totalActualMinutes,
    required this.scheduledDayCount,
    required this.bestCurrentStreak,
    required this.bestEverStreak,
    required this.mostConsistentHabit,
    required this.leastConsistentHabit,
    required this.habitBreakdown,
    required this.dailyPoints,
    required this.weekdayRates,
  });

  final int totalScheduled;
  final int completed;
  final int partial;
  final int skipped;
  final int missed;
  final int pending;
  final int totalActualMinutes;
  final int scheduledDayCount;
  final int bestCurrentStreak;
  final int bestEverStreak;
  final HabitConsistencyItem? mostConsistentHabit;
  final HabitConsistencyItem? leastConsistentHabit;
  final List<HabitConsistencyItem> habitBreakdown;
  final List<DailyHabitPoint> dailyPoints;

  /// Map of ISO weekday (1=Mon..7=Sun) to completion percent for days with data.
  final Map<int, double> weekdayRates;

  int get applicableDenominator => completed + partial + missed;

  double? get completionPercent => applicableDenominator == 0
      ? null
      : (completed / applicableDenominator) * 100.0;

  double get averageMinutesPerScheduledDay =>
      scheduledDayCount == 0 ? 0.0 : totalActualMinutes / scheduledDayCount;

  bool get hasAnyData => totalScheduled > 0 || totalActualMinutes > 0;

  static const empty = HabitAnalyticsSummary(
    totalScheduled: 0,
    completed: 0,
    partial: 0,
    skipped: 0,
    missed: 0,
    pending: 0,
    totalActualMinutes: 0,
    scheduledDayCount: 0,
    bestCurrentStreak: 0,
    bestEverStreak: 0,
    mostConsistentHabit: null,
    leastConsistentHabit: null,
    habitBreakdown: [],
    dailyPoints: [],
    weekdayRates: {},
  );
}

/// Daily bucket for task analytics charts.
class DailyTaskPoint {
  const DailyTaskPoint({
    required this.date,
    required this.createdCount,
    required this.completedCount,
    required this.pendingAssignedCount,
    required this.inProgressAssignedCount,
    required this.cancelledAssignedCount,
    required this.estimatedMinutes,
  });

  final DateTime date;
  final int createdCount;

  /// Tasks whose `completedAt` (or fallback) fell on this local date.
  final int completedCount;
  final int pendingAssignedCount;
  final int inProgressAssignedCount;
  final int cancelledAssignedCount;

  /// Estimated workload of non-cancelled tasks assigned to this date.
  final int estimatedMinutes;
}

/// Aggregated task metrics and chart series for the selected date range.
class TaskAnalyticsSummary {
  const TaskAnalyticsSummary({
    required this.createdInPeriod,
    required this.completedInPeriod,
    required this.assignedInPeriod,
    required this.completedAmongAssigned,
    required this.pendingInPeriod,
    required this.inProgressInPeriod,
    required this.cancelledInPeriod,
    required this.overdueCount,
    required this.totalEstimatedMinutes,
    required this.estimatedTaskCount,
    required this.priorityCounts,
    required this.completedByCategory,
    required this.dailyPoints,
  });

  /// Tasks created (`createdAt`) within `[start, end]`.
  final int createdInPeriod;

  /// Tasks completed (`completedAt`) within `[start, end]`.
  final int completedInPeriod;

  /// Non-cancelled tasks assigned (`scheduledDate`) within `[start, end]`.
  final int assignedInPeriod;

  /// Tasks assigned within `[start, end]` whose current status is `completed`.
  final int completedAmongAssigned;

  /// Pending tasks assigned within `[start, end]`.
  final int pendingInPeriod;

  /// In-progress tasks assigned within `[start, end]`.
  final int inProgressInPeriod;

  /// Cancelled tasks assigned within `[start, end]`.
  final int cancelledInPeriod;

  /// Currently open (`pending` / `in_progress`) tasks strictly before `today`.
  final int overdueCount;

  /// Sum of `estimatedDurationMinutes` across non-cancelled assigned tasks.
  final int totalEstimatedMinutes;

  /// Count of non-cancelled assigned tasks that specify an estimated duration.
  final int estimatedTaskCount;

  /// Priority distribution of non-cancelled tasks assigned within `[start, end]`.
  final Map<TaskPriority, int> priorityCounts;

  /// Completed tasks (`completedAt` in range) grouped by category label.
  final Map<String, int> completedByCategory;

  final List<DailyTaskPoint> dailyPoints;

  /// Completion percentage across non-cancelled tasks assigned in range.
  double? get completionPercent => assignedInPeriod == 0
      ? null
      : (completedAmongAssigned / assignedInPeriod) * 100.0;

  double get averageEstimatedMinutes =>
      estimatedTaskCount == 0 ? 0.0 : totalEstimatedMinutes / estimatedTaskCount;

  bool get hasAnyData =>
      createdInPeriod > 0 ||
      completedInPeriod > 0 ||
      assignedInPeriod > 0 ||
      cancelledInPeriod > 0 ||
      overdueCount > 0;

  static const empty = TaskAnalyticsSummary(
    createdInPeriod: 0,
    completedInPeriod: 0,
    assignedInPeriod: 0,
    completedAmongAssigned: 0,
    pendingInPeriod: 0,
    inProgressInPeriod: 0,
    cancelledInPeriod: 0,
    overdueCount: 0,
    totalEstimatedMinutes: 0,
    estimatedTaskCount: 0,
    priorityCounts: {},
    completedByCategory: {},
    dailyPoints: [],
  );
}

/// Activity summary for one cell in the 12-month calendar heatmap.
class HeatmapDayActivity {
  const HeatmapDayActivity({
    required this.date,
    required this.scheduledHabits,
    required this.completedHabits,
    required this.partialHabits,
    required this.skippedHabits,
    required this.missedHabits,
    required this.pendingHabits,
    required this.completedTasks,
    required this.isPastOrToday,
    required this.isToday,
  });

  final DateTime date;
  final int scheduledHabits;
  final int completedHabits;
  final int partialHabits;
  final int skippedHabits;
  final int missedHabits;
  final int pendingHabits;
  final int completedTasks;
  final bool isPastOrToday;
  final bool isToday;

  int get totalCompletedUnits => completedHabits + completedTasks;

  bool get hasScheduledActivity => scheduledHabits > 0 || completedTasks > 0;

  /// True when at least one scheduled habit went missed/incomplete on a past day.
  bool get hasScheduledButIncomplete =>
      isPastOrToday &&
      !isToday &&
      (missedHabits > 0 ||
          (scheduledHabits > 0 &&
              completedHabits + skippedHabits < scheduledHabits));

  /// Intensity level `0..4` derived strictly from real recorded activity.
  int get intensityLevel {
    final score = completedHabits + completedTasks;
    if (score == 0 && partialHabits == 0) {
      return 0;
    }
    if (score == 0 && partialHabits > 0) {
      return 1;
    }
    if (score == 1) {
      return 1;
    }
    if (score == 2) {
      return 2;
    }
    if (score <= 4) {
      return 3;
    }
    return 4;
  }
}

/// Deterministic, data-backed observation displayed in "Your Insights".
class ObservationItem {
  const ObservationItem({required this.text});

  final String text;
}

/// Combined summary merging independent habit and task metrics.
class CombinedOverviewSummary {
  const CombinedOverviewSummary({
    required this.overallProductivityPercent,
    required this.habitsCompletedToday,
    required this.habitsScheduledToday,
    required this.tasksCompletedToday,
    required this.tasksScheduledToday,
    required this.totalActualHabitMinutes,
    required this.totalEstimatedTaskMinutes,
    required this.weeklyHabitConsistencyPercent,
    required this.periodComparison,
  });

  final double? overallProductivityPercent;
  final int habitsCompletedToday;
  final int habitsScheduledToday;
  final int tasksCompletedToday;
  final int tasksScheduledToday;
  final int totalActualHabitMinutes;
  final int totalEstimatedTaskMinutes;
  final double? weeklyHabitConsistencyPercent;
  final PeriodComparison periodComparison;
}

/// Complete analytics snapshot consumed by [InsightsScreen].
class InsightsSnapshot {
  const InsightsSnapshot({
    required this.range,
    required this.today,
    required this.habitSummary,
    required this.taskSummary,
    required this.focusSummary,
    required this.combinedOverview,
    required this.heatmapByDate,
    required this.observations,
  });

  final AnalyticsDateRange range;
  final DateTime today;
  final HabitAnalyticsSummary habitSummary;
  final TaskAnalyticsSummary taskSummary;
  final FocusAnalyticsSummary focusSummary;
  final CombinedOverviewSummary combinedOverview;
  final Map<String, HeatmapDayActivity> heatmapByDate;
  final List<ObservationItem> observations;
}
