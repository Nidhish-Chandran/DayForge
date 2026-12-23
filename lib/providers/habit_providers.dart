import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/habit_models.dart';
import '../repositories/habit_repository.dart';
import 'dashboard_provider.dart';
import 'database_provider.dart';
import 'notification_providers.dart';

/// Active filter tab selected on the Habits screen.
class HabitFilterNotifier extends Notifier<HabitFilter> {
  @override
  HabitFilter build() => HabitFilter.all;

  void select(HabitFilter filter) {
    state = filter;
  }
}

final habitFilterProvider = NotifierProvider<HabitFilterNotifier, HabitFilter>(
  HabitFilterNotifier.new,
);

/// Watches all habit-scoped categories from the repository.
final habitCategoriesProvider = StreamProvider<List<HabitCategoryItem>>((ref) {
  return ref.watch(habitRepositoryProvider).watchCategories();
});

/// Watches today's scheduled, active (non-paused, non-archived) habits.
final todayScheduledHabitsProvider =
    StreamProvider<List<ScheduledHabitEntry>>((ref) {
      final today = ref.watch(currentDateProvider);
      return ref.watch(habitRepositoryProvider).watchTodayScheduledHabits(today);
    });

/// Watches habits matching the currently selected [HabitFilter].
final filteredHabitsProvider = StreamProvider<List<ScheduledHabitEntry>>((ref) {
  final filter = ref.watch(habitFilterProvider);
  final today = ref.watch(currentDateProvider);
  return ref
      .watch(habitRepositoryProvider)
      .watchFilteredHabits(filter: filter, today: today);
});

/// Watches full detail data (stats, streaks, calendar history) for one habit.
final habitDetailProvider =
    StreamProvider.family<HabitDetailData?, int>((ref, habitId) {
      final today = ref.watch(currentDateProvider);
      return ref
          .watch(habitRepositoryProvider)
          .watchHabitDetail(habitId: habitId, today: today);
    });

/// Synchronizes today's occurrences and rolls past pending rows to missed.
final habitSyncProvider = FutureProvider<void>((ref) async {
  final today = ref.watch(currentDateProvider);
  final repository = ref.watch(habitRepositoryProvider);
  await repository.markOverduePendingAsMissed(today: today);
  await repository.ensureOccurrencesForDate(date: today, today: today);
});

/// Command controller delegating all habit mutations to [HabitRepository].
class HabitController {
  HabitController(this._repository, this._today, this._onMutated);

  final HabitRepository _repository;
  final DateTime _today;
  final Future<void> Function() _onMutated;

  Future<HabitCategoryItem> createCategory(String name) {
    return _repository.createCategory(name: name);
  }

  Future<int> createHabit(HabitDraft draft) async {
    final id = await _repository.createHabit(draft, today: _today);
    await _onMutated();
    return id;
  }

  Future<void> updateHabit(int habitId, HabitDraft draft) async {
    await _repository.updateHabit(
      habitId: habitId,
      draft: draft,
      today: _today,
    );
    await _onMutated();
  }

  Future<void> pauseHabit(int habitId) async {
    await _repository.pauseHabit(habitId: habitId, onDate: _today);
    await _onMutated();
  }

  Future<void> resumeHabit(int habitId) async {
    await _repository.resumeHabit(habitId: habitId, onDate: _today);
    await _onMutated();
  }

  Future<void> archiveHabit(int habitId) async {
    await _repository.archiveHabit(habitId: habitId);
    await _onMutated();
  }

  Future<void> unarchiveHabit(int habitId) async {
    await _repository.unarchiveHabit(habitId: habitId);
    await _onMutated();
  }

  Future<void> deleteHabit(int habitId) async {
    await _repository.deleteHabit(habitId: habitId);
    await _onMutated();
  }

  Future<void> recordStatus({
    required int habitId,
    required DateTime date,
    required HabitOccurrenceStatus status,
    int? actualDurationMinutes,
    String notes = '',
  }) async {
    await _repository.recordOccurrenceStatus(
      habitId: habitId,
      date: date,
      status: status,
      actualDurationMinutes: actualDurationMinutes,
      notes: notes,
    );
    await _onMutated();
  }
}

final habitControllerProvider = Provider<HabitController>((ref) {
  final repository = ref.watch(habitRepositoryProvider);
  final today = ref.watch(currentDateProvider);
  return HabitController(repository, today, () async {
    try {
      await ref.read(notificationControllerProvider).reconcileAll();
    } catch (_) {
      // Best-effort reminder reconciliation must not block habit writes.
    }
  });
});
