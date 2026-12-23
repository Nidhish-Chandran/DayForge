import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dashboard_summary.dart';
import '../models/task_models.dart';
import '../repositories/task_repository.dart';
import 'dashboard_provider.dart';
import 'database_provider.dart';
import 'notification_providers.dart';

/// Selected calendar date shown on the Tasks screen.
class TaskSelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(currentDateProvider);

  void selectDate(DateTime date) {
    state = DateFormatting.dateOnly(date);
  }

  void shiftDays(int delta) {
    state = DateFormatting.addDays(state, delta);
  }

  void jumpToToday() {
    state = ref.read(currentDateProvider);
  }
}

final taskSelectedDateProvider =
    NotifierProvider<TaskSelectedDateNotifier, DateTime>(
      TaskSelectedDateNotifier.new,
    );

/// Active status filter on the Tasks screen.
class TaskFilterNotifier extends Notifier<TaskFilter> {
  @override
  TaskFilter build() => TaskFilter.all;

  void select(TaskFilter filter) {
    state = filter;
  }
}

final taskFilterProvider = NotifierProvider<TaskFilterNotifier, TaskFilter>(
  TaskFilterNotifier.new,
);

/// Watches all task-scoped categories.
final taskCategoriesProvider = StreamProvider<List<TaskCategoryItem>>((ref) {
  return ref.watch(taskRepositoryProvider).watchCategories();
});

/// Watches grouped tasks for the Tasks screen (overdue, date, upcoming, done).
final taskBoardProvider = StreamProvider<TaskBoardData>((ref) {
  final selectedDate = ref.watch(taskSelectedDateProvider);
  final today = ref.watch(currentDateProvider);
  final filter = ref.watch(taskFilterProvider);
  return ref.watch(taskRepositoryProvider).watchBoard(
    selectedDate: selectedDate,
    today: today,
    filter: filter,
  );
});

/// Watches full detail data for a single task.
final taskDetailProvider = StreamProvider.family<TaskItem?, int>((ref, taskId) {
  return ref.watch(taskRepositoryProvider).watchTaskDetail(taskId);
});

/// Command controller delegating all task mutations to [TaskRepository].
class TaskController {
  TaskController(this._repository, this._onMutated);

  final TaskRepository _repository;
  final Future<void> Function() _onMutated;

  Future<TaskCategoryItem> createCategory(String name) {
    return _repository.createCategory(name: name);
  }

  Future<int> createTask(TaskDraft draft) async {
    final id = await _repository.createTask(draft);
    await _onMutated();
    return id;
  }

  Future<void> updateTask(int taskId, TaskDraft draft) async {
    await _repository.updateTask(taskId: taskId, draft: draft);
    await _onMutated();
  }

  Future<void> setStatus(int taskId, TaskStatus status) async {
    await _repository.setTaskStatus(taskId: taskId, status: status);
    await _onMutated();
  }

  Future<void> completeTask(int taskId) async {
    await _repository.completeTask(taskId);
    await _onMutated();
  }

  Future<void> reopenTask(int taskId) async {
    await _repository.reopenTask(taskId);
    await _onMutated();
  }

  Future<void> changePriority(int taskId, TaskPriority priority) async {
    await _repository.changePriority(taskId: taskId, priority: priority);
    await _onMutated();
  }

  Future<void> rescheduleTask({
    required int taskId,
    required DateTime newDate,
    DateTime? newDeadline,
    bool updateDeadline = false,
  }) async {
    await _repository.rescheduleTask(
      taskId: taskId,
      newDate: newDate,
      newDeadline: newDeadline,
      updateDeadline: updateDeadline,
    );
    await _onMutated();
  }

  Future<int> addSubtask(int taskId, String title) {
    return _repository.addSubtask(taskId: taskId, title: title);
  }

  Future<void> toggleSubtask(int subtaskId, bool isCompleted) {
    return _repository.toggleSubtask(
      subtaskId: subtaskId,
      isCompleted: isCompleted,
    );
  }

  Future<void> deleteSubtask(int subtaskId) {
    return _repository.deleteSubtask(subtaskId);
  }

  Future<void> deleteTask(int taskId) async {
    await _repository.deleteTask(taskId);
    await _onMutated();
  }
}

final taskControllerProvider = Provider<TaskController>((ref) {
  final repository = ref.watch(taskRepositoryProvider);
  return TaskController(repository, () async {
    try {
      await ref.read(notificationControllerProvider).reconcileAll();
    } catch (_) {
      // Best-effort reminder reconciliation must not block task writes.
    }
  });
});
