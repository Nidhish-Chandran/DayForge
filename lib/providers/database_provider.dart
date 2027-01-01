import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../repositories/diary_repository.dart';
import '../repositories/habit_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/task_repository.dart';

/// Singleton Drift database provider. Tests can override this with an in-memory
/// [AppDatabase] using `NativeDatabase.memory()`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  return database;
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(appDatabaseProvider));
});

/// Independent repository for recurring habits and per-date occurrences.
final habitRepositoryProvider = Provider<HabitRepository>((ref) {
  return HabitRepository(ref.watch(appDatabaseProvider));
});

/// Independent repository for one-time, date-specific tasks.
final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(ref.watch(appDatabaseProvider));
});

/// Encrypted local repository for personal diary notes.
final diaryRepositoryProvider = Provider<DiaryRepository>((ref) {
  return DiaryRepository(ref.watch(appDatabaseProvider));
});
