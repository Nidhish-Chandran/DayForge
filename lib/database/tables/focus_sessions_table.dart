import 'package:drift/drift.dart';

import 'habits_table.dart';
import 'tasks_table.dart';

/// Persisted Focus Timer sessions (Pomodoro and custom durations).
///
/// Uses a unique `sessionKey` to prevent duplicate records, and stores
/// `lastResumedAt` + `accumulatedSeconds` so remaining time is reconstructed
/// accurately from wall-clock timestamps after backgrounding or reopening.
class FocusSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get sessionKey => text().withLength(min: 1, max: 80).unique()();

  /// `'focus'`, `'short_break'`, or `'long_break'`.
  TextColumn get sessionType => text().withDefault(const Constant('focus'))();

  /// `'running'`, `'paused'`, `'completed'`, `'interrupted'`, or `'cancelled'`.
  TextColumn get status => text().withDefault(const Constant('running'))();

  DateTimeColumn get startTimestamp => dateTime()();
  DateTimeColumn get endTimestamp => dateTime().nullable()();

  IntColumn get plannedDurationSeconds => integer()();

  /// Populated strictly for completed focus sessions.
  IntColumn get actualFocusedSeconds =>
      integer().withDefault(const Constant(0))();

  DateTimeColumn get lastResumedAt => dateTime().nullable()();
  IntColumn get accumulatedSeconds => integer().withDefault(const Constant(0))();

  IntColumn get linkedHabitId => integer()
      .nullable()
      .references(Habits, #id, onDelete: KeyAction.setNull)();

  IntColumn get linkedTaskId => integer()
      .nullable()
      .references(Tasks, #id, onDelete: KeyAction.setNull)();

  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
