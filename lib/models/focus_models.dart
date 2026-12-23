/// Type of timer interval in the Focus Timer module.
enum FocusSessionType {
  focus(storageValue: 'focus', label: 'Focus'),
  shortBreak(storageValue: 'short_break', label: 'Short Break'),
  longBreak(storageValue: 'long_break', label: 'Long Break');

  const FocusSessionType({required this.storageValue, required this.label});

  final String storageValue;
  final String label;

  static FocusSessionType fromStorage(String value) {
    for (final item in FocusSessionType.values) {
      if (item.storageValue == value) {
        return item;
      }
    }
    return FocusSessionType.focus;
  }
}

/// Lifecycle state of a persisted focus session.
enum FocusSessionStatus {
  running(storageValue: 'running', label: 'Running'),
  paused(storageValue: 'paused', label: 'Paused'),
  completed(storageValue: 'completed', label: 'Completed'),
  interrupted(storageValue: 'interrupted', label: 'Interrupted'),
  cancelled(storageValue: 'cancelled', label: 'Cancelled');

  const FocusSessionStatus({required this.storageValue, required this.label});

  final String storageValue;
  final String label;

  bool get isActive =>
      this == FocusSessionStatus.running || this == FocusSessionStatus.paused;

  static FocusSessionStatus fromStorage(String value) {
    for (final item in FocusSessionStatus.values) {
      if (item.storageValue == value) {
        return item;
      }
    }
    return FocusSessionStatus.interrupted;
  }
}

/// Customizable Pomodoro and timer defaults persisted in `app_settings`.
class FocusTimerPreferences {
  const FocusTimerPreferences({
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.sessionsBeforeLongBreak = 4,
  });

  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int sessionsBeforeLongBreak;

  static const defaults = FocusTimerPreferences();

  int durationSecondsFor(FocusSessionType type) {
    final minutes = switch (type) {
      FocusSessionType.focus => focusMinutes,
      FocusSessionType.shortBreak => shortBreakMinutes,
      FocusSessionType.longBreak => longBreakMinutes,
    };
    return minutes * 60;
  }

  FocusTimerPreferences copyWith({
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? sessionsBeforeLongBreak,
  }) {
    return FocusTimerPreferences(
      focusMinutes: focusMinutes ?? this.focusMinutes,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
      sessionsBeforeLongBreak:
          sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
    );
  }
}

/// Persisted record of a single focus or break timer session.
class FocusSessionRecord {
  const FocusSessionRecord({
    required this.id,
    required this.sessionKey,
    required this.sessionType,
    required this.status,
    required this.startTimestamp,
    this.endTimestamp,
    required this.plannedDurationSeconds,
    required this.actualFocusedSeconds,
    this.lastResumedAt,
    this.accumulatedSeconds = 0,
    this.linkedHabitId,
    this.linkedHabitTitle,
    this.linkedTaskId,
    this.linkedTaskTitle,
    this.notes = '',
  });

  final int id;
  final String sessionKey;
  final FocusSessionType sessionType;
  final FocusSessionStatus status;
  final DateTime startTimestamp;
  final DateTime? endTimestamp;
  final int plannedDurationSeconds;

  /// Only populated when `sessionType == focus` and `status == completed`.
  final int actualFocusedSeconds;
  final DateTime? lastResumedAt;
  final int accumulatedSeconds;
  final int? linkedHabitId;
  final String? linkedHabitTitle;
  final int? linkedTaskId;
  final String? linkedTaskTitle;
  final String notes;

  /// Calculates accurate elapsed seconds from persisted wall-clock timestamps.
  int elapsedSecondsAt(DateTime now) {
    if (status == FocusSessionStatus.completed) {
      return plannedDurationSeconds;
    }
    var elapsed = accumulatedSeconds;
    if (status == FocusSessionStatus.running && lastResumedAt != null) {
      final delta = now.difference(lastResumedAt!).inSeconds;
      if (delta > 0) {
        elapsed += delta;
      }
    }
    return elapsed.clamp(0, plannedDurationSeconds);
  }

  /// Calculates remaining seconds at [now] without relying on UI tick count.
  int remainingSecondsAt(DateTime now) {
    final remaining = plannedDurationSeconds - elapsedSecondsAt(now);
    return remaining < 0 ? 0 : remaining;
  }

  double progressAt(DateTime now) {
    if (plannedDurationSeconds <= 0) return 0;
    return (elapsedSecondsAt(now) / plannedDurationSeconds).clamp(0.0, 1.0);
  }
}

/// Daily bucket for focus time trend chart.
class DailyFocusPoint {
  const DailyFocusPoint({
    required this.date,
    required this.focusedMinutes,
    required this.completedSessions,
  });

  final DateTime date;
  final int focusedMinutes;
  final int completedSessions;
}

/// Focus session analytics calculated strictly from completed focus sessions.
class FocusAnalyticsSummary {
  const FocusAnalyticsSummary({
    required this.totalFocusedMinutes,
    required this.completedSessionCount,
    required this.dailyPoints,
    required this.minutesByHabit,
    required this.minutesByTask,
  });

  final int totalFocusedMinutes;
  final int completedSessionCount;
  final List<DailyFocusPoint> dailyPoints;
  final Map<String, int> minutesByHabit;
  final Map<String, int> minutesByTask;

  double get averageSessionMinutes =>
      completedSessionCount == 0
          ? 0.0
          : totalFocusedMinutes / completedSessionCount;

  bool get hasAnyData => completedSessionCount > 0;

  static const empty = FocusAnalyticsSummary(
    totalFocusedMinutes: 0,
    completedSessionCount: 0,
    dailyPoints: [],
    minutesByHabit: {},
    minutesByTask: {},
  );
}
