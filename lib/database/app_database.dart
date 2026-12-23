import 'package:drift/drift.dart';

import 'connection/connection.dart';
import 'tables/app_settings_table.dart';
import 'tables/categories_table.dart';
import 'tables/focus_sessions_table.dart';
import 'tables/habit_occurrences_table.dart';
import 'tables/habit_pause_intervals_table.dart';
import 'tables/habits_table.dart';
import 'tables/task_subtasks_table.dart';
import 'tables/tasks_table.dart';

part 'app_database.g.dart';

/// Primary local SQLite database for DayForge.
///
/// NOTE: Database-level encryption (e.g. SQLCipher) is NOT enabled yet in this
/// build. See `lib/services/encryption_service.dart` and `README.md`.
@DriftDatabase(
  tables: [
    AppSettings,
    Categories,
    Habits,
    HabitOccurrences,
    HabitPauseIntervals,
    Tasks,
    TaskSubtasks,
    FocusSessions,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? openDatabaseConnection());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await _createIndexes();
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.addColumn(habits, habits.isArchived);
        await migrator.addColumn(habits, habits.endDate);
        await migrator.addColumn(habits, habits.reminderHour);
        await migrator.addColumn(habits, habits.reminderMinute);
        await migrator.addColumn(habits, habits.pausedAt);
        await migrator.addColumn(habits, habits.archivedAt);
        await migrator.addColumn(habitOccurrences, habitOccurrences.completedAt);
        await migrator.createTable(habitPauseIntervals);
      }
      if (from < 3) {
        await migrator.addColumn(tasks, tasks.estimatedDurationMinutes);
        await migrator.createTable(taskSubtasks);
        await customStatement(
          "UPDATE tasks SET status = 'pending' WHERE status = 'open'",
        );
      }
      if (from < 4) {
        await migrator.addColumn(habits, habits.reminderEnabled);
        await migrator.addColumn(tasks, tasks.reminderMinutesBefore);
        await migrator.createTable(focusSessions);
      }
      await _createIndexes();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await _createIndexes();
    },
  );

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_tasks_scheduled_date '
      'ON tasks (scheduled_date)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks (status)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_task_subtasks_task_id '
      'ON task_subtasks (task_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_focus_sessions_start_timestamp '
      'ON focus_sessions (start_timestamp)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_focus_sessions_status '
      'ON focus_sessions (status)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_focus_sessions_habit_id '
      'ON focus_sessions (linked_habit_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_focus_sessions_task_id '
      'ON focus_sessions (linked_task_id)',
    );
  }
}
