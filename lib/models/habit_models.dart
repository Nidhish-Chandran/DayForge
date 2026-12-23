import 'dart:convert';

import 'dashboard_summary.dart';

/// Recurrence schedule type for a habit definition.
///
/// Habits are defined once and projected onto scheduled dates. Individual
/// completions live in `habit_occurrences` rather than duplicate habit rows.
enum HabitScheduleType {
  daily(storageValue: 'daily', label: 'Every day'),
  weekdays(storageValue: 'weekdays', label: 'Weekdays'),
  weekends(storageValue: 'weekends', label: 'Weekends'),
  custom(storageValue: 'custom', label: 'Custom weekdays');

  const HabitScheduleType({required this.storageValue, required this.label});

  final String storageValue;
  final String label;

  static HabitScheduleType fromStorage(String value) {
    for (final item in HabitScheduleType.values) {
      if (item.storageValue == value) {
        return item;
      }
    }
    // Backwards-compatible mapping for any earlier 'weekly' rows.
    if (value == 'weekly') {
      return HabitScheduleType.custom;
    }
    return HabitScheduleType.daily;
  }
}

/// Completion outcome recorded for a single habit occurrence date.
enum HabitOccurrenceStatus {
  pending(storageValue: 'pending', label: 'Pending'),
  completed(storageValue: 'completed', label: 'Completed'),
  partial(storageValue: 'partial', label: 'Partial'),
  skipped(storageValue: 'skipped', label: 'Skipped'),
  missed(storageValue: 'missed', label: 'Missed');

  const HabitOccurrenceStatus({
    required this.storageValue,
    required this.label,
  });

  final String storageValue;
  final String label;

  static HabitOccurrenceStatus fromStorage(String value) {
    for (final item in HabitOccurrenceStatus.values) {
      if (item.storageValue == value) {
        return item;
      }
    }
    return HabitOccurrenceStatus.pending;
  }
}

/// Filter tabs shown on the Habits screen.
enum HabitFilter {
  all(label: 'All'),
  active(label: 'Active'),
  paused(label: 'Paused'),
  archived(label: 'Archived');

  const HabitFilter({required this.label});

  final String label;
}

/// Encoded schedule metadata stored in `habits.schedule_config_json`.
class HabitScheduleConfig {
  const HabitScheduleConfig({this.weekdays = const {}});

  /// ISO weekday numbers: 1 = Monday .. 7 = Sunday.
  final Set<int> weekdays;

  String toJsonString() {
    final sorted = weekdays.toList()..sort();
    return jsonEncode({'weekdays': sorted});
  }

  static HabitScheduleConfig fromJsonString(String raw) {
    if (raw.trim().isEmpty) {
      return const HabitScheduleConfig();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final days = decoded['weekdays'];
        if (days is List) {
          final parsed = <int>{};
          for (final entry in days) {
            if (entry is int && entry >= 1 && entry <= 7) {
              parsed.add(entry);
            }
          }
          return HabitScheduleConfig(weekdays: parsed);
        }
      }
    } on FormatException {
      return const HabitScheduleConfig();
    }
    return const HabitScheduleConfig();
  }
}

/// Category record scoped to habits.
class HabitCategoryItem {
  const HabitCategoryItem({
    required this.id,
    required this.name,
    this.colorHex,
  });

  final int id;
  final String name;
  final String? colorHex;
}

/// Pause window recorded when a habit is paused and optionally resumed.
class HabitPauseWindow {
  const HabitPauseWindow({
    required this.startDate,
    this.endDate,
  });

  /// Canonical `YYYY-MM-DD` start date (inclusive).
  final String startDate;

  /// Canonical `YYYY-MM-DD` end date (inclusive), or `null` if still paused.
  final String? endDate;

  bool containsDate(String isoDate) {
    if (isoDate.compareTo(startDate) < 0) {
      return false;
    }
    if (endDate == null) {
      return true;
    }
    return isoDate.compareTo(endDate!) <= 0;
  }
}

/// Domain model representing a habit definition (stored once).
class HabitDefinition {
  const HabitDefinition({
    required this.id,
    required this.title,
    required this.description,
    this.categoryId,
    this.categoryName,
    required this.scheduleType,
    required this.customWeekdays,
    this.targetDurationMinutes,
    required this.isPaused,
    required this.isArchived,
    required this.startDate,
    this.endDate,
    this.reminderHour,
    this.reminderMinute,
    this.reminderEnabled = true,
    required this.createdAt,
    required this.updatedAt,
    this.pausedAt,
    this.archivedAt,
  });

  final int id;
  final String title;
  final String description;
  final int? categoryId;
  final String? categoryName;
  final HabitScheduleType scheduleType;
  final Set<int> customWeekdays;
  final int? targetDurationMinutes;
  final bool isPaused;
  final bool isArchived;
  final String startDate;
  final String? endDate;
  final int? reminderHour;
  final int? reminderMinute;
  final bool reminderEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? pausedAt;
  final DateTime? archivedAt;

  String get frequencyLabel {
    switch (scheduleType) {
      case HabitScheduleType.daily:
        return 'Every day';
      case HabitScheduleType.weekdays:
        return 'Weekdays (Mon–Fri)';
      case HabitScheduleType.weekends:
        return 'Weekends (Sat–Sun)';
      case HabitScheduleType.custom:
        if (customWeekdays.isEmpty) {
          return 'Custom weekdays';
        }
        final sorted = customWeekdays.toList()..sort();
        return sorted.map(DateFormatting.shortWeekdayLabel).join(', ');
    }
  }

  String? get reminderLabel {
    if (reminderHour == null || reminderMinute == null) {
      return null;
    }
    return DateFormatting.formatTimeOfDay(reminderHour!, reminderMinute!);
  }
}

/// Domain model representing one date occurrence of a habit.
class HabitOccurrenceRecord {
  const HabitOccurrenceRecord({
    this.id,
    required this.habitId,
    required this.occurrenceDate,
    required this.status,
    this.actualDurationMinutes,
    this.completionRatio = 0.0,
    this.notes = '',
    this.completedAt,
    this.recordedAt,
  });

  final int? id;
  final int habitId;
  final String occurrenceDate;
  final HabitOccurrenceStatus status;
  final int? actualDurationMinutes;
  final double completionRatio;
  final String notes;
  final DateTime? completedAt;
  final DateTime? recordedAt;
}

/// Input payload used to create or update a habit definition.
class HabitDraft {
  const HabitDraft({
    required this.title,
    this.description = '',
    this.categoryId,
    required this.scheduleType,
    this.customWeekdays = const {},
    this.targetDurationMinutes,
    required this.startDate,
    this.endDate,
    this.reminderHour,
    this.reminderMinute,
    this.reminderEnabled = true,
  });

  final String title;
  final String description;
  final int? categoryId;
  final HabitScheduleType scheduleType;
  final Set<int> customWeekdays;
  final int? targetDurationMinutes;
  final DateTime startDate;
  final DateTime? endDate;
  final int? reminderHour;
  final int? reminderMinute;
  final bool reminderEnabled;
}

/// Combined view model pairing a habit definition with its status on a date.
class ScheduledHabitEntry {
  const ScheduledHabitEntry({
    required this.habit,
    required this.occurrence,
    required this.isScheduledOnDate,
    required this.isPausedOnDate,
  });

  final HabitDefinition habit;
  final HabitOccurrenceRecord? occurrence;
  final bool isScheduledOnDate;
  final bool isPausedOnDate;

  HabitOccurrenceStatus get status =>
      occurrence?.status ?? HabitOccurrenceStatus.pending;

  int get actualMinutes => occurrence?.actualDurationMinutes ?? 0;

  double get progress {
    if (status == HabitOccurrenceStatus.completed) {
      return 1.0;
    }
    if (status == HabitOccurrenceStatus.partial) {
      final target = habit.targetDurationMinutes;
      if (target != null && target > 0) {
        return (actualMinutes / target).clamp(0.0, 0.99);
      }
      return (occurrence?.completionRatio ?? 0.5).clamp(0.05, 0.99);
    }
    return 0.0;
  }
}

/// Streak and aggregate statistics computed from scheduled occurrences.
class HabitStreakSummary {
  const HabitStreakSummary({
    required this.currentStreak,
    required this.bestStreak,
    required this.totalCompletedDays,
    required this.totalPartialDays,
    required this.totalSkippedDays,
    required this.totalMissedDays,
    required this.totalActualMinutes,
  });

  final int currentStreak;
  final int bestStreak;
  final int totalCompletedDays;
  final int totalPartialDays;
  final int totalSkippedDays;
  final int totalMissedDays;
  final int totalActualMinutes;

  static const empty = HabitStreakSummary(
    currentStreak: 0,
    bestStreak: 0,
    totalCompletedDays: 0,
    totalPartialDays: 0,
    totalSkippedDays: 0,
    totalMissedDays: 0,
    totalActualMinutes: 0,
  );
}

/// Full data bundle for the Habit Detail screen.
class HabitDetailData {
  const HabitDetailData({
    required this.habit,
    required this.stats,
    required this.occurrencesByDate,
    required this.pauseWindows,
    required this.recentHistory,
  });

  final HabitDefinition habit;
  final HabitStreakSummary stats;
  final Map<String, HabitOccurrenceRecord> occurrencesByDate;
  final List<HabitPauseWindow> pauseWindows;
  final List<HabitOccurrenceRecord> recentHistory;
}

/// Read-only habit metrics displayed on the dashboard.
class HabitOverview {
  const HabitOverview({
    required this.activeHabits,
    required this.pausedHabits,
    required this.scheduledToday,
    required this.completedToday,
    required this.partialToday,
  });

  final int activeHabits;
  final int pausedHabits;
  final int scheduledToday;
  final int completedToday;
  final int partialToday;

  static const empty = HabitOverview(
    activeHabits: 0,
    pausedHabits: 0,
    scheduledToday: 0,
    completedToday: 0,
    partialToday: 0,
  );
}
