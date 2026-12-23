import 'package:drift/drift.dart';

import 'habits_table.dart';

/// Recorded pause intervals for a habit.
///
/// Prevents generating new occurrences while paused and ensures resuming never
/// retroactively marks paused dates as missed or creates occurrences for them.
class HabitPauseIntervals extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId =>
      integer().references(Habits, #id, onDelete: KeyAction.cascade)();

  /// Inclusive canonical `YYYY-MM-DD` date when the pause started.
  TextColumn get startDate => text().withLength(min: 10, max: 10)();

  /// Inclusive canonical `YYYY-MM-DD` date when the pause ended, or `null` if active.
  TextColumn get endDate => text().withLength(min: 10, max: 10).nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
