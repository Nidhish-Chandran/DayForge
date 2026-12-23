import 'package:drift/drift.dart';

import 'categories_table.dart';

/// One-time, date-specific tasks.
///
/// Tasks are strictly separate from habits and intentionally carry no
/// recurrence columns so they never automatically repeat.
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 160)();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id, onDelete: KeyAction.setNull)();

  /// Canonical `YYYY-MM-DD` date this task is scheduled for.
  TextColumn get scheduledDate => text().withLength(min: 10, max: 10)();

  /// Optional exact deadline timestamp.
  DateTimeColumn get deadline => dateTime().nullable()();

  /// Optional per-task reminder timing in minutes before [deadline].
  /// `null` uses the user's default preference; `-1` disables reminders.
  IntColumn get reminderMinutesBefore => integer().nullable()();

  /// Storage value from `TaskPriority` (`low`, `medium`, `high`, `urgent`).
  TextColumn get priority => text().withDefault(const Constant('medium'))();

  /// Storage value from `TaskStatus` (`pending`, `in_progress`, `completed`, `cancelled`).
  TextColumn get status => text().withDefault(const Constant('pending'))();

  /// Optional estimated effort in minutes.
  IntColumn get estimatedDurationMinutes => integer().nullable()();

  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
