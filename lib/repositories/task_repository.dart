import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/dashboard_summary.dart';
import '../models/task_models.dart';

/// Data access layer strictly for one-time, date-specific tasks and subtasks.
///
/// Tasks are strictly separate from recurring habits and never automatically
/// repeat. Deleting a task permanently removes the task and cascades removal
/// of its subtasks (`ON DELETE CASCADE`).
class TaskRepository {
  TaskRepository(this._database);

  static const String categoryScope = 'task';

  final AppDatabase _database;

  // ---------------------------------------------------------------------------
  // Mapping & sorting helpers
  // ---------------------------------------------------------------------------

  Map<int, String> _categoryNames(List<Category> rows) => {
    for (final row in rows) row.id: row.name,
  };

  Map<int, List<TaskSubtaskItem>> _groupSubtasks(List<TaskSubtask> rows) {
    final grouped = <int, List<TaskSubtaskItem>>{};
    for (final row in rows) {
      grouped.putIfAbsent(row.taskId, () => []).add(
            TaskSubtaskItem(
              id: row.id,
              taskId: row.taskId,
              title: row.title,
              isCompleted: row.isCompleted,
              sortOrder: row.sortOrder,
            ),
          );
    }
    for (final list in grouped.values) {
      list.sort((a, b) {
        final orderCmp = a.sortOrder.compareTo(b.sortOrder);
        if (orderCmp != 0) return orderCmp;
        return a.id.compareTo(b.id);
      });
    }
    return grouped;
  }

  TaskItem _mapTask(
    Task row,
    Map<int, String> categoryNames,
    Map<int, List<TaskSubtaskItem>> subtasksByTask,
  ) {
    return TaskItem(
      id: row.id,
      title: row.title,
      description: row.description,
      categoryId: row.categoryId,
      categoryName: row.categoryId != null ? categoryNames[row.categoryId!] : null,
      scheduledDate: row.scheduledDate,
      deadline: row.deadline,
      reminderMinutesBefore: row.reminderMinutesBefore,
      priority: TaskPriority.fromStorage(row.priority),
      status: TaskStatus.fromStorage(row.status),
      estimatedDurationMinutes: row.estimatedDurationMinutes,
      subtasks: subtasksByTask[row.id] ?? const [],
      completedAt: row.completedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  int _compareTasks(TaskItem a, TaskItem b) {
    final dateCmp = a.scheduledDate.compareTo(b.scheduledDate);
    if (dateCmp != 0) return dateCmp;
    final priorityCmp = a.priority.sortOrder.compareTo(b.priority.sortOrder);
    if (priorityCmp != 0) return priorityCmp;
    if (a.deadline != null && b.deadline != null) {
      final deadlineCmp = a.deadline!.compareTo(b.deadline!);
      if (deadlineCmp != 0) return deadlineCmp;
    } else if (a.deadline != null) {
      return -1;
    } else if (b.deadline != null) {
      return 1;
    }
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  Stream<_TaskSnapshot> _watchSnapshot() {
    final controller = StreamController<_TaskSnapshot>();

    List<Task> tasks = const [];
    List<Category> categories = const [];
    List<TaskSubtask> subtasks = const [];
    var hasTasks = false;
    var hasCategories = false;
    var hasSubtasks = false;

    void emit() {
      if (!hasTasks || !hasCategories || !hasSubtasks || controller.isClosed) {
        return;
      }
      controller.add(
        _TaskSnapshot(
          tasks: tasks,
          categories: categories,
          subtasks: subtasks,
        ),
      );
    }

    final tasksSub = _database.select(_database.tasks).watch().listen(
      (rows) {
        tasks = rows;
        hasTasks = true;
        emit();
      },
      onError: controller.addError,
    );

    final categoriesQuery = _database.select(_database.categories)
      ..where((t) => t.scope.equals(categoryScope))
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    final categoriesSub = categoriesQuery.watch().listen(
      (rows) {
        categories = rows;
        hasCategories = true;
        emit();
      },
      onError: controller.addError,
    );

    final subtasksSub = _database
        .select(_database.taskSubtasks)
        .watch()
        .listen(
          (rows) {
            subtasks = rows;
            hasSubtasks = true;
            emit();
          },
          onError: controller.addError,
        );

    controller.onCancel = () async {
      await tasksSub.cancel();
      await categoriesSub.cancel();
      await subtasksSub.cancel();
    };

    return controller.stream;
  }

  // ---------------------------------------------------------------------------
  // Streams
  // ---------------------------------------------------------------------------

  Stream<List<TaskCategoryItem>> watchCategories() {
    final query = _database.select(_database.categories)
      ..where((t) => t.scope.equals(categoryScope))
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.watch().map(
      (rows) => rows
          .map(
            (row) => TaskCategoryItem(
              id: row.id,
              name: row.name,
              colorHex: row.colorHex,
            ),
          )
          .toList(),
    );
  }

  Stream<TaskOverview> watchOverviewForDate(DateTime date) {
    final isoDate = DateFormatting.toIsoDate(date);
    return _database.select(_database.tasks).watch().map((rows) {
      var scheduledToday = 0;
      var pendingToday = 0;
      var inProgressToday = 0;
      var completedToday = 0;
      var overdueCount = 0;
      var totalEstimatedMinutesToday = 0;

      for (final task in rows) {
        final status = TaskStatus.fromStorage(task.status);
        if (task.scheduledDate == isoDate) {
          if (status != TaskStatus.cancelled) {
            scheduledToday++;
            totalEstimatedMinutesToday += task.estimatedDurationMinutes ?? 0;
          }
          switch (status) {
            case TaskStatus.pending:
              pendingToday++;
              break;
            case TaskStatus.inProgress:
              inProgressToday++;
              break;
            case TaskStatus.completed:
              completedToday++;
              break;
            case TaskStatus.cancelled:
              break;
          }
        } else if (task.scheduledDate.compareTo(isoDate) < 0 && status.isOpen) {
          overdueCount++;
        }
      }

      return TaskOverview(
        scheduledToday: scheduledToday,
        pendingToday: pendingToday,
        inProgressToday: inProgressToday,
        completedToday: completedToday,
        overdueCount: overdueCount,
        totalEstimatedMinutesToday: totalEstimatedMinutesToday,
      );
    });
  }

  Stream<TaskBoardData> watchBoard({
    required DateTime selectedDate,
    required DateTime today,
    required TaskFilter filter,
  }) {
    final selectedIso = DateFormatting.toIsoDate(selectedDate);
    final todayIso = DateFormatting.toIsoDate(today);

    return _watchSnapshot().map((snapshot) {
      final categoryMap = _categoryNames(snapshot.categories);
      final subtasksMap = _groupSubtasks(snapshot.subtasks);

      final overdue = <TaskItem>[];
      final forDate = <TaskItem>[];
      final upcoming = <TaskItem>[];
      final completed = <TaskItem>[];

      for (final row in snapshot.tasks) {
        final item = _mapTask(row, categoryMap, subtasksMap);
        if (!filter.matches(item.status)) {
          continue;
        }

        if (item.status == TaskStatus.completed) {
          completed.add(item);
          if (item.scheduledDate == selectedIso) {
            forDate.add(item);
          }
          continue;
        }

        if (item.scheduledDate == selectedIso) {
          forDate.add(item);
        } else if (item.scheduledDate.compareTo(todayIso) < 0 &&
            item.status.isOpen) {
          overdue.add(item);
        } else if (item.scheduledDate.compareTo(selectedIso) > 0) {
          upcoming.add(item);
        }
      }

      overdue.sort(_compareTasks);
      forDate.sort(_compareTasks);
      upcoming.sort(_compareTasks);
      completed.sort((a, b) {
        final aDone = a.completedAt ?? a.updatedAt;
        final bDone = b.completedAt ?? b.updatedAt;
        return bDone.compareTo(aDone);
      });

      return TaskBoardData(
        selectedDate: DateFormatting.dateOnly(selectedDate),
        today: DateFormatting.dateOnly(today),
        overdueTasks: overdue,
        dateTasks: forDate,
        upcomingTasks: upcoming,
        completedTasks: completed,
      );
    });
  }

  Stream<TaskItem?> watchTaskDetail(int taskId) {
    return _watchSnapshot().map((snapshot) {
      Task? row;
      for (final candidate in snapshot.tasks) {
        if (candidate.id == taskId) {
          row = candidate;
          break;
        }
      }
      if (row == null) return null;
      return _mapTask(
        row,
        _categoryNames(snapshot.categories),
        _groupSubtasks(snapshot.subtasks),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------------

  Future<TaskCategoryItem> createCategory({
    required String name,
    String? colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Category name cannot be empty.');
    }

    final existing = await (_database.select(_database.categories)
          ..where(
            (t) => t.scope.equals(categoryScope) & t.name.equals(trimmed),
          ))
        .getSingleOrNull();
    if (existing != null) {
      return TaskCategoryItem(
        id: existing.id,
        name: existing.name,
        colorHex: existing.colorHex,
      );
    }

    final id = await _database.into(_database.categories).insert(
      CategoriesCompanion.insert(
        name: trimmed,
        scope: categoryScope,
        colorHex: Value(colorHex),
      ),
    );
    return TaskCategoryItem(id: id, name: trimmed, colorHex: colorHex);
  }

  // ---------------------------------------------------------------------------
  // Mutations (transactional where multiple records change)
  // ---------------------------------------------------------------------------

  void _validateDraft(TaskDraft draft) {
    if (draft.title.trim().isEmpty) {
      throw ArgumentError('Task title is required.');
    }
    if (draft.estimatedDurationMinutes != null &&
        draft.estimatedDurationMinutes! < 0) {
      throw ArgumentError('Estimated duration cannot be negative.');
    }
    for (final subtask in draft.subtasks) {
      if (subtask.title.trim().isEmpty) {
        throw ArgumentError('Subtask title cannot be empty.');
      }
    }
  }

  Future<int> createTask(TaskDraft draft) async {
    _validateDraft(draft);
    final scheduledIso = DateFormatting.toIsoDate(draft.scheduledDate);

    return _database.transaction(() async {
      final now = DateTime.now();
      final taskId = await _database.into(_database.tasks).insert(
        TasksCompanion.insert(
          title: draft.title.trim(),
          description: Value(draft.description.trim()),
          categoryId: Value(draft.categoryId),
          scheduledDate: scheduledIso,
          deadline: Value(draft.deadline),
          reminderMinutesBefore: Value(draft.reminderMinutesBefore),
          priority: Value(draft.priority.storageValue),
          status: Value(draft.status.storageValue),
          estimatedDurationMinutes: Value(
            draft.estimatedDurationMinutes == 0
                ? null
                : draft.estimatedDurationMinutes,
          ),
          completedAt: Value(
            draft.status == TaskStatus.completed ? now : null,
          ),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
      );

      for (var i = 0; i < draft.subtasks.length; i++) {
        final subtask = draft.subtasks[i];
        await _database.into(_database.taskSubtasks).insert(
          TaskSubtasksCompanion.insert(
            taskId: taskId,
            title: subtask.title.trim(),
            isCompleted: Value(subtask.isCompleted),
            sortOrder: Value(i),
          ),
        );
      }

      return taskId;
    });
  }

  Future<void> updateTask({
    required int taskId,
    required TaskDraft draft,
  }) async {
    _validateDraft(draft);
    final scheduledIso = DateFormatting.toIsoDate(draft.scheduledDate);

    await _database.transaction(() async {
      final existing = await (_database.select(_database.tasks)
            ..where((t) => t.id.equals(taskId)))
          .getSingleOrNull();
      if (existing == null) {
        throw StateError('Task $taskId not found.');
      }

      final now = DateTime.now();
      final wasCompleted =
          TaskStatus.fromStorage(existing.status) == TaskStatus.completed;
      final completedAt = draft.status == TaskStatus.completed
          ? (wasCompleted ? existing.completedAt ?? now : now)
          : null;

      await (_database.update(_database.tasks)
            ..where((t) => t.id.equals(taskId)))
          .write(
        TasksCompanion(
          title: Value(draft.title.trim()),
          description: Value(draft.description.trim()),
          categoryId: Value(draft.categoryId),
          scheduledDate: Value(scheduledIso),
          deadline: Value(draft.deadline),
          reminderMinutesBefore: Value(draft.reminderMinutesBefore),
          priority: Value(draft.priority.storageValue),
          status: Value(draft.status.storageValue),
          estimatedDurationMinutes: Value(
            draft.estimatedDurationMinutes == 0
                ? null
                : draft.estimatedDurationMinutes,
          ),
          completedAt: Value(completedAt),
          updatedAt: Value(now),
        ),
      );

      // Synchronize checklist subtasks cleanly inside the same transaction.
      final currentSubtasks = await (_database.select(_database.taskSubtasks)
            ..where((t) => t.taskId.equals(taskId)))
          .get();
      final keepIds = <int>{};

      for (var i = 0; i < draft.subtasks.length; i++) {
        final item = draft.subtasks[i];
        if (item.id != null) {
          keepIds.add(item.id!);
          await (_database.update(_database.taskSubtasks)
                ..where((t) => t.id.equals(item.id!) & t.taskId.equals(taskId)))
              .write(
            TaskSubtasksCompanion(
              title: Value(item.title.trim()),
              isCompleted: Value(item.isCompleted),
              sortOrder: Value(i),
            ),
          );
        } else {
          final insertedId = await _database.into(_database.taskSubtasks).insert(
            TaskSubtasksCompanion.insert(
              taskId: taskId,
              title: item.title.trim(),
              isCompleted: Value(item.isCompleted),
              sortOrder: Value(i),
            ),
          );
          keepIds.add(insertedId);
        }
      }

      for (final old in currentSubtasks) {
        if (!keepIds.contains(old.id)) {
          await (_database.delete(_database.taskSubtasks)
                ..where((t) => t.id.equals(old.id)))
              .go();
        }
      }
    });
  }

  Future<void> setTaskStatus({
    required int taskId,
    required TaskStatus status,
  }) async {
    final now = DateTime.now();
    await (_database.update(_database.tasks)
          ..where((t) => t.id.equals(taskId)))
        .write(
      TasksCompanion(
        status: Value(status.storageValue),
        completedAt: Value(status == TaskStatus.completed ? now : null),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> completeTask(int taskId) {
    return setTaskStatus(taskId: taskId, status: TaskStatus.completed);
  }

  Future<void> reopenTask(int taskId) {
    return setTaskStatus(taskId: taskId, status: TaskStatus.pending);
  }

  Future<void> changePriority({
    required int taskId,
    required TaskPriority priority,
  }) async {
    await (_database.update(_database.tasks)
          ..where((t) => t.id.equals(taskId)))
        .write(
      TasksCompanion(
        priority: Value(priority.storageValue),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Moves a single task to a new assigned date (never duplicates the task).
  Future<void> rescheduleTask({
    required int taskId,
    required DateTime newDate,
    DateTime? newDeadline,
    bool updateDeadline = false,
  }) async {
    final newIso = DateFormatting.toIsoDate(newDate);
    await (_database.update(_database.tasks)
          ..where((t) => t.id.equals(taskId)))
        .write(
      TasksCompanion(
        scheduledDate: Value(newIso),
        deadline: updateDeadline ? Value(newDeadline) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> addSubtask({
    required int taskId,
    required String title,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Subtask title cannot be empty.');
    }
    return _database.transaction(() async {
      final existing = await (_database.select(_database.taskSubtasks)
            ..where((t) => t.taskId.equals(taskId)))
          .get();
      return _database.into(_database.taskSubtasks).insert(
        TaskSubtasksCompanion.insert(
          taskId: taskId,
          title: trimmed,
          sortOrder: Value(existing.length),
        ),
      );
    });
  }

  Future<void> toggleSubtask({
    required int subtaskId,
    required bool isCompleted,
  }) async {
    await (_database.update(_database.taskSubtasks)
          ..where((t) => t.id.equals(subtaskId)))
        .write(
      TaskSubtasksCompanion(isCompleted: Value(isCompleted)),
    );
  }

  Future<void> deleteSubtask(int subtaskId) async {
    await (_database.delete(_database.taskSubtasks)
          ..where((t) => t.id.equals(subtaskId)))
        .go();
  }

  /// Permanently deletes a task and cascades removal of its subtasks.
  Future<void> deleteTask(int taskId) async {
    await _database.transaction(() async {
      await (_database.delete(_database.tasks)
            ..where((t) => t.id.equals(taskId)))
          .go();
    });
  }
}

class _TaskSnapshot {
  const _TaskSnapshot({
    required this.tasks,
    required this.categories,
    required this.subtasks,
  });

  final List<Task> tasks;
  final List<Category> categories;
  final List<TaskSubtask> subtasks;
}
