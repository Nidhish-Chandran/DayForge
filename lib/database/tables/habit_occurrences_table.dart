import 'package:drift/drift.dart';

import 'habits_table.dart';

/// Individual completion record for a single habit on a single calendar date.
///
/// Enforces uniqueness on `(habitId, occurrenceDate)` so a habit never creates
/// duplicate habit rows for subsequent days.
class HabitOccurrences extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId =>
      integer().references(Habits, #id, onDelete: KeyAction.cascade)();

  /// Canonical `YYYY-MM-DD` date of this occurrence.
  TextColumn get occurrenceDate => text().withLength(min: 10, max: 10)();

  /// Storage value from `HabitOccurrenceStatus`.
  TextColumn get status => text().withDefault(const Constant('pending'))();

  /// Recorded actual duration in minutes.
  IntColumn get actualDurationMinutes => integer().nullable()();

  /// Normalized completion ratio from `0.0` to `1.0` for partial completion.
  RealColumn get completionRatio => real().withDefault(const Constant(0.0))();

  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Timestamp set when marked `completed`.
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get recordedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {habitId, occurrenceDate},
  ];
}
