import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/app_theme_mode.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/repositories/settings_repository.dart';
import 'package:dayforge/repositories/task_repository.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('theme preference defaults to dark and persists changes', () async {
    final repository = SettingsRepository(database);

    expect(await repository.readThemePreference(), AppThemePreference.dark);

    await repository.saveThemePreference(AppThemePreference.light);
    expect(await repository.readThemePreference(), AppThemePreference.light);

    await repository.saveThemePreference(AppThemePreference.system);
    expect(await repository.readThemePreference(), AppThemePreference.system);
  });

  test('habit occurrences enforce unique (habitId, occurrenceDate)', () async {
    final habitId = await database.into(database.habits).insert(
      HabitsCompanion.insert(
        title: 'Read',
        startDate: '2026-12-22',
      ),
    );

    await database.into(database.habitOccurrences).insert(
      HabitOccurrencesCompanion.insert(
        habitId: habitId,
        occurrenceDate: '2026-12-22',
        status: const Value('completed'),
      ),
    );

    expect(
      () => database.into(database.habitOccurrences).insert(
        HabitOccurrencesCompanion.insert(
          habitId: habitId,
          occurrenceDate: '2026-12-22',
          status: const Value('partial'),
        ),
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('habit and task overviews remain independent', () async {
    final today = DateTime(2026, 12, 22);
    final habitRepo = HabitRepository(database);
    final taskRepo = TaskRepository(database);

    final habitId = await database.into(database.habits).insert(
      HabitsCompanion.insert(
        title: 'Walk',
        startDate: '2026-12-22',
      ),
    );
    await database.into(database.habits).insert(
      HabitsCompanion.insert(
        title: 'Stretch',
        startDate: '2026-12-22',
        isPaused: const Value(true),
      ),
    );
    await database.into(database.habitOccurrences).insert(
      HabitOccurrencesCompanion.insert(
        habitId: habitId,
        occurrenceDate: '2026-12-22',
        status: const Value('completed'),
      ),
    );

    await database.into(database.tasks).insert(
      TasksCompanion.insert(
        title: 'Pay electricity bill',
        scheduledDate: '2026-12-22',
      ),
    );
    await database.into(database.tasks).insert(
      TasksCompanion.insert(
        title: 'Renew library book',
        scheduledDate: '2026-12-20',
      ),
    );

    final habitOverview = await habitRepo.watchOverviewForDate(today).first;
    final taskOverview = await taskRepo.watchOverviewForDate(today).first;

    expect(habitOverview.activeHabits, 1);
    expect(habitOverview.pausedHabits, 1);
    expect(habitOverview.completedToday, 1);

    expect(taskOverview.scheduledToday, 1);
    expect(taskOverview.completedToday, 0);
    expect(taskOverview.overdueCount, 1);
  });
}
