import 'dashboard_summary.dart';

/// Priority levels for one-time, date-specific tasks.
///
/// Tasks are strictly independent from recurring habits and never auto-repeat.
enum TaskPriority {
  low(storageValue: 'low', label: 'Low', sortOrder: 3),
  medium(storageValue: 'medium', label: 'Medium', sortOrder: 2),
  high(storageValue: 'high', label: 'High', sortOrder: 1),
  urgent(storageValue: 'urgent', label: 'Urgent', sortOrder: 0);

  const TaskPriority({
    required this.storageValue,
    required this.label,
    required this.sortOrder,
  });

  final String storageValue;
  final String label;
  final int sortOrder;

  static TaskPriority fromStorage(String value) {
    for (final item in TaskPriority.values) {
      if (item.storageValue == value) {
        return item;
      }
    }
    return TaskPriority.medium;
  }
}

/// Lifecycle state for a one-time task.
enum TaskStatus {
  pending(storageValue: 'pending', label: 'Pending'),
  inProgress(storageValue: 'in_progress', label: 'In Progress'),
  completed(storageValue: 'completed', label: 'Completed'),
  cancelled(storageValue: 'cancelled', label: 'Cancelled');

  const TaskStatus({required this.storageValue, required this.label});

  final String storageValue;
  final String label;

  bool get isClosed =>
      this == TaskStatus.completed || this == TaskStatus.cancelled;

  bool get isOpen => !isClosed;

  static TaskStatus fromStorage(String value) {
    // Backwards-compatible mapping for legacy 'open' rows from schema v1/v2.
    if (value == 'open') {
      return TaskStatus.pending;
    }
    for (final item in TaskStatus.values) {
      if (item.storageValue == value) {
        return item;
      }
    }
    return TaskStatus.pending;
  }
}

/// Filter options on the Tasks screen.
enum TaskFilter {
  all(label: 'All'),
  pending(label: 'Pending'),
  inProgress(label: 'In Progress'),
  completed(label: 'Completed'),
  cancelled(label: 'Cancelled');

  const TaskFilter({required this.label});

  final String label;

  bool matches(TaskStatus status) {
    return switch (this) {
      TaskFilter.all => true,
      TaskFilter.pending => status == TaskStatus.pending,
      TaskFilter.inProgress => status == TaskStatus.inProgress,
      TaskFilter.completed => status == TaskStatus.completed,
      TaskFilter.cancelled => status == TaskStatus.cancelled,
    };
  }
}

/// Category record scoped strictly to tasks.
class TaskCategoryItem {
  const TaskCategoryItem({
    required this.id,
    required this.name,
    this.colorHex,
  });

  final int id;
  final String name;
  final String? colorHex;
}

/// Checklist subtask attached to a single task.
class TaskSubtaskItem {
  const TaskSubtaskItem({
    required this.id,
    required this.taskId,
    required this.title,
    required this.isCompleted,
    required this.sortOrder,
  });

  final int id;
  final int taskId;
  final String title;
  final bool isCompleted;
  final int sortOrder;
}

/// Mutable draft entry for creating/editing subtasks in the task form.
class TaskSubtaskDraft {
  const TaskSubtaskDraft({
    this.id,
    required this.title,
    this.isCompleted = false,
  });

  final int? id;
  final String title;
  final bool isCompleted;
}

/// Domain model representing a one-time, date-specific task with subtasks.
class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.description,
    this.categoryId,
    this.categoryName,
    required this.scheduledDate,
    this.deadline,
    this.reminderMinutesBefore,
    required this.priority,
    required this.status,
    this.estimatedDurationMinutes,
    this.subtasks = const [],
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final String description;
  final int? categoryId;
  final String? categoryName;

  /// Canonical local `YYYY-MM-DD` assigned date.
  final String scheduledDate;

  /// Optional exact deadline date/time.
  final DateTime? deadline;
  final int? reminderMinutesBefore;
  final TaskPriority priority;
  final TaskStatus status;
  final int? estimatedDurationMinutes;
  final List<TaskSubtaskItem> subtasks;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool isOverdueOn(DateTime today) {
    if (status.isClosed) {
      return false;
    }
    final todayIso = DateFormatting.toIsoDate(today);
    return scheduledDate.compareTo(todayIso) < 0;
  }

  int get completedSubtaskCount =>
      subtasks.where((item) => item.isCompleted).length;

  String? get formattedDeadline {
    final value = deadline;
    if (value == null) return null;
    final datePart = DateFormatting.formatShortDate(value);
    if (value.hour == 0 && value.minute == 0) {
      return datePart;
    }
    final timePart = DateFormatting.formatTimeOfDay(value.hour, value.minute);
    return '$datePart at $timePart';
  }
}

/// Validated input payload for creating or updating a task.
class TaskDraft {
  const TaskDraft({
    required this.title,
    this.description = '',
    this.categoryId,
    required this.scheduledDate,
    this.deadline,
    this.reminderMinutesBefore,
    this.priority = TaskPriority.medium,
    this.status = TaskStatus.pending,
    this.estimatedDurationMinutes,
    this.subtasks = const [],
  });

  final String title;
  final String description;
  final int? categoryId;
  final DateTime scheduledDate;
  final DateTime? deadline;
  final int? reminderMinutesBefore;
  final TaskPriority priority;
  final TaskStatus status;
  final int? estimatedDurationMinutes;
  final List<TaskSubtaskDraft> subtasks;
}

/// Grouped task sections rendered on the Tasks screen.
class TaskBoardData {
  const TaskBoardData({
    required this.selectedDate,
    required this.today,
    required this.overdueTasks,
    required this.dateTasks,
    required this.upcomingTasks,
    required this.completedTasks,
  });

  final DateTime selectedDate;
  final DateTime today;
  final List<TaskItem> overdueTasks;
  final List<TaskItem> dateTasks;
  final List<TaskItem> upcomingTasks;
  final List<TaskItem> completedTasks;

  bool get isEmpty =>
      overdueTasks.isEmpty &&
      dateTasks.isEmpty &&
      upcomingTasks.isEmpty &&
      completedTasks.isEmpty;
}

/// Read-only task metrics displayed on the Home dashboard.
class TaskOverview {
  const TaskOverview({
    required this.scheduledToday,
    required this.pendingToday,
    required this.inProgressToday,
    required this.completedToday,
    required this.overdueCount,
    required this.totalEstimatedMinutesToday,
  });

  final int scheduledToday;
  final int pendingToday;
  final int inProgressToday;
  final int completedToday;
  final int overdueCount;
  final int totalEstimatedMinutesToday;

  static const empty = TaskOverview(
    scheduledToday: 0,
    pendingToday: 0,
    inProgressToday: 0,
    completedToday: 0,
    overdueCount: 0,
    totalEstimatedMinutesToday: 0,
  );
}
