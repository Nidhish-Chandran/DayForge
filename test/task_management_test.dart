import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/habit_models.dart';
import 'package:dayforge/models/task_models.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/repositories/task_repository.dart';
import 'package:dayforge/screens/home_screen.dart';
import 'package:dayforge/screens/tasks_screen.dart';

void main() {
  late AppDatabase database;
  late TaskRepository taskRepository;
  late HabitRepository habitRepository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    taskRepository = TaskRepository(database);
    habitRepository = HabitRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('creates a task with category, deadline, priority, and subtasks', () async {
    final category = await taskRepository.createCategory(name: 'Work');
    final deadline = DateTime(2026, 12, 22, 17, 30);

    final taskId = await taskRepository.createTask(
      TaskDraft(
        title: 'Prepare sprint notes',
        description: 'Summarize action items',
        categoryId: category.id,
        scheduledDate: DateTime(2026, 12, 22),
        deadline: deadline,
        priority: TaskPriority.urgent,
        estimatedDurationMinutes: 45,
        subtasks: const [
          TaskSubtaskDraft(title: 'Collect metrics'),
          TaskSubtaskDraft(title: 'Draft summary', isCompleted: true),
        ],
      ),
    );

    final task = await taskRepository.watchTaskDetail(taskId).first;
    expect(task, isNotNull);
    expect(task!.title, 'Prepare sprint notes');
    expect(task.description, 'Summarize action items');
    expect(task.categoryName, 'Work');
    expect(task.priority, TaskPriority.urgent);
    expect(task.status, TaskStatus.pending);
    expect(task.estimatedDurationMinutes, 45);
    expect(task.deadline, deadline);
    expect(task.subtasks.length, 2);
    expect(task.completedSubtaskCount, 1);
  });

  test('edits task fields and synchronizes subtasks without duplicates', () async {
    final taskId = await taskRepository.createTask(
      TaskDraft(
        title: 'Draft proposal',
        scheduledDate: DateTime(2026, 12, 22),
        subtasks: const [
          TaskSubtaskDraft(title: 'Outline'),
          TaskSubtaskDraft(title: 'Budget'),
        ],
      ),
    );

    final created = await taskRepository.watchTaskDetail(taskId).first;
    final outlineId = created!.subtasks.first.id;

    await taskRepository.updateTask(
      taskId: taskId,
      draft: TaskDraft(
        title: 'Finalize proposal',
        description: 'Ready for review',
        scheduledDate: DateTime(2026, 12, 23),
        priority: TaskPriority.high,
        status: TaskStatus.inProgress,
        estimatedDurationMinutes: 90,
        subtasks: [
          TaskSubtaskDraft(
            id: outlineId,
            title: 'Outline (done)',
            isCompleted: true,
          ),
          const TaskSubtaskDraft(title: 'Timeline'),
        ],
      ),
    );

    final allTasks = await database.select(database.tasks).get();
    expect(allTasks.length, 1);

    final updated = await taskRepository.watchTaskDetail(taskId).first;
    expect(updated!.title, 'Finalize proposal');
    expect(updated.status, TaskStatus.inProgress);
    expect(updated.priority, TaskPriority.high);
    expect(updated.scheduledDate, '2026-12-23');
    expect(updated.estimatedDurationMinutes, 90);
    expect(updated.subtasks.map((s) => s.title).toList(), [
      'Outline (done)',
      'Timeline',
    ]);
    expect(updated.subtasks.first.isCompleted, isTrue);
  });

  test('deletes a task and cascades removal of its subtasks', () async {
    final taskId = await taskRepository.createTask(
      TaskDraft(
        title: 'Clean inbox',
        scheduledDate: DateTime(2026, 12, 22),
        subtasks: const [
          TaskSubtaskDraft(title: 'Archive old threads'),
        ],
      ),
    );

    await taskRepository.deleteTask(taskId);

    final task = await taskRepository.watchTaskDetail(taskId).first;
    final remainingSubtasks = await (database.select(
      database.taskSubtasks,
    )..where((t) => t.taskId.equals(taskId))).get();
    expect(task, isNull);
    expect(remainingSubtasks, isEmpty);
  });

  test('completes and reopens a task with accurate completedAt', () async {
    final taskId = await taskRepository.createTask(
      TaskDraft(
        title: 'Pay rent',
        scheduledDate: DateTime(2026, 12, 22),
      ),
    );

    await taskRepository.completeTask(taskId);
    final done = await taskRepository.watchTaskDetail(taskId).first;
    expect(done!.status, TaskStatus.completed);
    expect(done.completedAt, isNotNull);

    await taskRepository.reopenTask(taskId);
    final reopened = await taskRepository.watchTaskDetail(taskId).first;
    expect(reopened!.status, TaskStatus.pending);
    expect(reopened.completedAt, isNull);
  });

  test('changes priority and reschedules without duplicating task', () async {
    final taskId = await taskRepository.createTask(
      TaskDraft(
        title: 'Book dental checkup',
        scheduledDate: DateTime(2026, 12, 20),
        priority: TaskPriority.low,
      ),
    );

    await taskRepository.changePriority(
      taskId: taskId,
      priority: TaskPriority.urgent,
    );
    await taskRepository.rescheduleTask(
      taskId: taskId,
      newDate: DateTime(2026, 12, 24),
    );

    final rows = await database.select(database.tasks).get();
    expect(rows.length, 1);
    expect(rows.first.priority, 'urgent');
    expect(rows.first.scheduledDate, '2026-12-24');
  });

  test('calculates overdue, today, and upcoming task sections accurately', () async {
    final today = DateTime(2026, 12, 22);

    await taskRepository.createTask(
      TaskDraft(
        title: 'Overdue open task',
        scheduledDate: DateTime(2026, 12, 20),
        estimatedDurationMinutes: 20,
      ),
    );
    await taskRepository.createTask(
      TaskDraft(
        title: 'Old completed task',
        scheduledDate: DateTime(2026, 12, 19),
        status: TaskStatus.completed,
      ),
    );
    await taskRepository.createTask(
      TaskDraft(
        title: 'Today task',
        scheduledDate: today,
        estimatedDurationMinutes: 30,
      ),
    );
    await taskRepository.createTask(
      TaskDraft(
        title: 'Today done task',
        scheduledDate: today,
        status: TaskStatus.completed,
        estimatedDurationMinutes: 15,
      ),
    );
    await taskRepository.createTask(
      TaskDraft(
        title: 'Today cancelled task',
        scheduledDate: today,
        status: TaskStatus.cancelled,
        estimatedDurationMinutes: 60,
      ),
    );
    await taskRepository.createTask(
      TaskDraft(
        title: 'Upcoming task',
        scheduledDate: DateTime(2026, 12, 25),
      ),
    );

    final board = await taskRepository
        .watchBoard(
          selectedDate: today,
          today: today,
          filter: TaskFilter.all,
        )
        .first;
    expect(board.overdueTasks.map((t) => t.title).toList(), [
      'Overdue open task',
    ]);
    expect(
      board.dateTasks.map((t) => t.title).toSet(),
      {'Today task', 'Today done task', 'Today cancelled task'},
    );
    expect(board.upcomingTasks.map((t) => t.title).toList(), [
      'Upcoming task',
    ]);
    expect(
      board.completedTasks.map((t) => t.title).toSet(),
      {'Today done task', 'Old completed task'},
    );

    final overview = await taskRepository.watchOverviewForDate(today).first;
    expect(overview.overdueCount, 1);
    expect(overview.pendingToday, 1);
    expect(overview.completedToday, 1);
    expect(overview.scheduledToday, 2); // excludes cancelled
    expect(overview.totalEstimatedMinutesToday, 45); // excludes cancelled
  });

  test('supports adding, toggling, and deleting subtasks', () async {
    final taskId = await taskRepository.createTask(
      TaskDraft(
        title: 'Grocery run',
        scheduledDate: DateTime(2026, 12, 22),
      ),
    );

    final subId = await taskRepository.addSubtask(
      taskId: taskId,
      title: 'Buy oats',
    );
    await taskRepository.toggleSubtask(subtaskId: subId, isCompleted: true);

    var task = await taskRepository.watchTaskDetail(taskId).first;
    expect(task!.subtasks.length, 1);
    expect(task.subtasks.first.isCompleted, isTrue);

    await taskRepository.deleteSubtask(subId);
    task = await taskRepository.watchTaskDetail(taskId).first;
    expect(task!.subtasks, isEmpty);
  });

  test('persists tasks and subtasks across database close and reopen', () async {
    final tempDir = await Directory.systemTemp.createTemp('dayforge_task_test_');
    final dbFile = File('${tempDir.path}/dayforge_test.sqlite');

    try {
      final firstDb = AppDatabase(NativeDatabase(dbFile));
      final firstRepo = TaskRepository(firstDb);
      final taskId = await firstRepo.createTask(
        TaskDraft(
          title: 'Persist me',
          scheduledDate: DateTime(2026, 12, 22),
          priority: TaskPriority.high,
          estimatedDurationMinutes: 40,
          subtasks: const [TaskSubtaskDraft(title: 'Step 1')],
        ),
      );
      await firstDb.close();

      final secondDb = AppDatabase(NativeDatabase(dbFile));
      final secondRepo = TaskRepository(secondDb);
      final loaded = await secondRepo.watchTaskDetail(taskId).first;
      expect(loaded, isNotNull);
      expect(loaded!.title, 'Persist me');
      expect(loaded.priority, TaskPriority.high);
      expect(loaded.estimatedDurationMinutes, 40);
      expect(loaded.subtasks.length, 1);
      await secondDb.close();
    } finally {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('keeps habit functionality completely unaffected by task operations', () async {
    final today = DateTime(2026, 12, 22);
    final habitId = await habitRepository.createHabit(
      HabitDraft(
        title: 'Daily Walk',
        scheduleType: HabitScheduleType.daily,
        targetDurationMinutes: 30,
        startDate: today,
      ),
      today: today,
    );
    await taskRepository.createTask(
      TaskDraft(
        title: 'Send invoice',
        scheduledDate: today,
      ),
    );
    await taskRepository.createCategory(name: 'Finance');

    final habitOverview =
        await habitRepository.watchOverviewForDate(today).first;
    final habitCategories = await habitRepository.watchCategories().first;
    expect(habitOverview.activeHabits, 1);
    expect(habitOverview.scheduledToday, 1);
    expect(habitCategories, isEmpty); // task category stays scoped to tasks

    await habitRepository.recordOccurrenceStatus(
      habitId: habitId,
      date: today,
      status: HabitOccurrenceStatus.completed,
    );
    final taskOverview = await taskRepository.watchOverviewForDate(today).first;
    expect(taskOverview.completedToday, 0);
    expect(taskOverview.pendingToday, 1);
  });

  testWidgets('Tasks screen renders date bar, filters, and Add button', (
    tester,
  ) async {
    final testDb = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(testDb),
          currentDateProvider.overrideWithValue(DateTime(2026, 12, 22)),
        ],
        child: const MaterialApp(home: TasksScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add task'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    for (final filter in ['All', 'Pending', 'In Progress', 'Completed', 'Cancelled']) {
      expect(find.text(filter), findsOneWidget);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(testDb.close);
  });

  testWidgets('Home dashboard displays today pending, done, overdue, and estimate', (
    tester,
  ) async {
    final testDb = AppDatabase(NativeDatabase.memory());
    final today = DateTime(2026, 12, 22);
    final repo = TaskRepository(testDb);
    await repo.createTask(
      TaskDraft(
        title: 'Write docs',
        scheduledDate: today,
        estimatedDurationMinutes: 30,
      ),
    );
    await repo.createTask(
      TaskDraft(
        title: 'Backup drive',
        scheduledDate: today,
        status: TaskStatus.completed,
        estimatedDurationMinutes: 20,
      ),
    );
    await repo.createTask(
      TaskDraft(
        title: 'Call bank',
        scheduledDate: DateTime(2026, 12, 20),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(testDb),
          currentDateProvider.overrideWithValue(today),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('1 pending'), findsWidgets);
    expect(find.textContaining('1 overdue'), findsWidgets);
    expect(find.textContaining('50m'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('View all tasks'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('View all tasks'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(testDb.close);
  });
}
