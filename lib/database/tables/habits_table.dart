import 'package:drift/drift.dart';

import 'categories_table.dart';

/// Recurring habit definitions.
///
/// Each habit exists once regardless of how many days it appears on.
/// Per-date completion records are stored independently in [HabitOccurrences].
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id, onDelete: KeyAction.setNull)();

  /// Storage value from `HabitScheduleType` (`daily`, `weekdays`, `weekends`, `custom`).
  TextColumn get scheduleType => text().withDefault(const Constant('daily'))();

  /// JSON configuration describing weekdays for custom schedules.
  TextColumn get scheduleConfigJson =>
      text().withDefault(const Constant('{}'))();

  /// Target session length in minutes, when applicable.
  IntColumn get targetDurationMinutes => integer().nullable()();

  BoolColumn get isPaused => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  /// Canonical `YYYY-MM-DD` start date from which the habit is scheduled.
  TextColumn get startDate => text().withLength(min: 10, max: 10)();

  /// Optional canonical `YYYY-MM-DD` end date (inclusive).
  TextColumn get endDate => text().withLength(min: 10, max: 10).nullable()();

  /// Optional reminder time hour (0-23).
  IntColumn get reminderHour => integer().nullable()();

  /// Optional reminder time minute (0-59).
  IntColumn get reminderMinute => integer().nullable()();

  /// Enables or disables local notifications for this individual habit.
  BoolColumn get reminderEnabled =>
      boolean().withDefault(const Constant(true))();

  DateTimeColumn get pausedAt => dateTime().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
