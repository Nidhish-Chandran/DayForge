import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../models/task_models.dart';
import 'database_provider.dart';

/// Provides the current calendar date for dashboard queries.
/// Override in tests for deterministic dates.
final currentDateProvider = Provider<DateTime>((ref) {
  return DateFormatting.dateOnly(DateTime.now());
});

/// Independent live habit overview stream for the active day.
final habitOverviewProvider = StreamProvider<HabitOverview>((ref) {
  final date = ref.watch(currentDateProvider);
  return ref.watch(habitRepositoryProvider).watchOverviewForDate(date);
});

/// Independent live task overview stream for the active day.
final taskOverviewProvider = StreamProvider<TaskOverview>((ref) {
  final date = ref.watch(currentDateProvider);
  return ref.watch(taskRepositoryProvider).watchOverviewForDate(date);
});

/// Live board slice for today's date (always unfiltered) reused by Home.
final homeTaskBoardProvider = StreamProvider<TaskBoardData>((ref) {
  final date = ref.watch(currentDateProvider);
  return ref.watch(taskRepositoryProvider).watchBoard(
    selectedDate: date,
    today: date,
    filter: TaskFilter.all,
  );
});
