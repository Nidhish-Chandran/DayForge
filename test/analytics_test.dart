import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/analytics_models.dart';
import 'package:dayforge/models/habit_models.dart';
import 'package:dayforge/models/task_models.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/repositories/analytics_repository.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/repositories/task_repository.dart';
import 'package:dayforge/screens/insights_screen.dart';
import 'package:dayforge/services/analytics_engine.dart';

void main() {
  test('empty database produces honest null percentages and empty states', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final range = AnalyticsDateRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    );

    final snapshot = AnalyticsEngine.compute(
      range: range,
      today: today,
      habits: const [],
      occurrences: const [],
      pausesByHabit: const {},
      tasks: const [],
    );

    expect(snapshot.habitSummary.completionPercent, isNull);
    expect(snapshot.habitSummary.totalScheduled, 0);
    expect(snapshot.habitSummary.mostConsistentHabit, isNull);
    expect(snapshot.taskSummary.completionPercent, isNull);
    expect(snapshot.taskSummary.overdueCount, 0);
    expect(
      snapshot.combinedOverview.periodComparison.direction,
      TrendDirection.insufficientData,
    );
    expect(snapshot.observations.single.text, contains('Not enough activity'));
  });

  test(
    'habit completion %, partial, skipped, missed, paused, and unscheduled',
    () {
      // Custom Mon/Wed/Fri starting Mon Dec 7, evaluated on Mon Dec 21.
      final habit = _habit(
        id: 1,
        title: 'Java Practice',
        scheduleType: HabitScheduleType.custom,
        customWeekdays: const {
          DateTime.monday,
          DateTime.wednesday,
          DateTime.friday,
        },
        startDate: '2026-12-07',
        targetDurationMinutes: 60,
      );
      // Pause on Wed Dec 16..Thu Dec 17 (excludes Dec 16 completely).
      final pauses = {
        1: const [
          HabitPauseWindow(startDate: '2026-12-16', endDate: '2026-12-17'),
        ],
      };
      final occurrences = [
        _occ(1, '2026-12-07', HabitOccurrenceStatus.completed, 60), // done
        _occ(1, '2026-12-09', HabitOccurrenceStatus.partial, 30), // partial
        _occ(1, '2026-12-11', HabitOccurrenceStatus.skipped, 0), // skipped
        _occ(1, '2026-12-14', HabitOccurrenceStatus.missed, 0), // missed
        // 2026-12-16 paused -> excluded!
        _occ(1, '2026-12-18', HabitOccurrenceStatus.completed, 60), // done
        // 2026-12-21 today pending -> excluded from denominator!
      ];

      final summary = AnalyticsEngine.computeHabitSummary(
        range: AnalyticsDateRange(
          start: DateTime(2026, 12, 7),
          end: DateTime(2026, 12, 21),
        ),
        today: DateTime(2026, 12, 21),
        habits: [habit],
        occurrences: occurrences,
        pausesByHabit: pauses,
      );

      // Scheduled: Dec 7, 9, 11, 14, 18, 21 = 6 (Dec 16 paused!)
      expect(summary.totalScheduled, 6);
      expect(summary.completed, 2);
      expect(summary.partial, 1);
      expect(summary.skipped, 1);
      expect(summary.missed, 1);
      expect(summary.pending, 1);
      // Applicable denom = completed(2) + partial(1) + missed(1) = 4 -> 50%
      expect(summary.applicableDenominator, 4);
      expect(summary.completionPercent, closeTo(50.0, 0.001));
      expect(summary.totalActualMinutes, 150);
      // Streak matches Phase 2: Dec 18 completed, Dec 21 pending -> current 1, best 1.
      expect(summary.bestCurrentStreak, 1);
      expect(summary.bestEverStreak, 1);
      expect(summary.mostConsistentHabit?.title, 'Java Practice');
    },
  );

  test(
    'task analytics excludes cancelled, tracks overdue, and separates dates',
    () {
      final today = DateTime(2026, 12, 22);
      final range = AnalyticsDateRange(
        start: DateTime(2026, 12, 18),
        end: today,
      );

      final tasks = [
        // Created before range, assigned before range, completed inside range.
        _task(
          id: 1,
          title: 'Finish taxes',
          categoryName: 'Finance',
          scheduledDate: '2026-12-10',
          createdAt: DateTime(2026, 12, 1),
          completedAt: DateTime(2026, 12, 20, 14),
          status: TaskStatus.completed,
          priority: TaskPriority.high,
          estimatedMinutes: 60,
        ),
        // Assigned inside range, still pending.
        _task(
          id: 2,
          title: 'Write tests',
          categoryName: 'Work',
          scheduledDate: '2026-12-22',
          createdAt: DateTime(2026, 12, 21),
          status: TaskStatus.pending,
          priority: TaskPriority.urgent,
          estimatedMinutes: 30,
        ),
        // Assigned inside range, completed inside range.
        _task(
          id: 3,
          title: 'Ship patch',
          categoryName: 'Work',
          scheduledDate: '2026-12-21',
          createdAt: DateTime(2026, 12, 21),
          completedAt: DateTime(2026, 12, 21, 18),
          status: TaskStatus.completed,
          priority: TaskPriority.medium,
          estimatedMinutes: 45,
        ),
        // Assigned inside range, cancelled -> excluded from % & workload!
        _task(
          id: 4,
          title: 'Old meeting',
          scheduledDate: '2026-12-22',
          createdAt: DateTime(2026, 12, 19),
          status: TaskStatus.cancelled,
          priority: TaskPriority.low,
          estimatedMinutes: 120,
        ),
        // Open and strictly before today -> overdue!
        _task(
          id: 5,
          title: 'Call dentist',
          scheduledDate: '2026-12-15',
          createdAt: DateTime(2026, 12, 14),
          status: TaskStatus.pending,
          priority: TaskPriority.medium,
          estimatedMinutes: 15,
        ),
      ];

      final summary = AnalyticsEngine.computeTaskSummary(
        range: range,
        today: today,
        tasks: tasks,
      );

      // Created in Dec 18..22: ids 2, 3, 4 = 3
      expect(summary.createdInPeriod, 3);
      // Completed by completedAt in Dec 18..22: ids 1, 3 = 2
      expect(summary.completedInPeriod, 2);
      // Non-cancelled assigned in Dec 18..22: ids 2, 3 = 2
      expect(summary.assignedInPeriod, 2);
      expect(summary.completedAmongAssigned, 1);
      expect(summary.cancelledInPeriod, 1);
      expect(summary.completionPercent, closeTo(50.0, 0.001));
      // Only id 5 is overdue (id 1 was completed!).
      expect(summary.overdueCount, 1);
      // Estimated workload of non-cancelled assigned: 30 + 45 = 75m (avg 37.5m).
      expect(summary.totalEstimatedMinutes, 75);
      expect(summary.averageEstimatedMinutes, closeTo(37.5, 0.001));
      expect(summary.completedByCategory['Work'], 1);
      expect(summary.completedByCategory['Finance'], 1);
    },
  );

  test('previous period comparison reports improving/declining/insufficient', () {
    final today = DateTime(2026, 12, 14);
    final range = AnalyticsDateRange(
      start: DateTime(2026, 12, 8),
      end: today, // 7 days; previous = Dec 1..Dec 7
    );
    final habit = _habit(
      id: 1,
      title: 'Read',
      scheduleType: HabitScheduleType.daily,
      startDate: '2026-12-01',
    );
    final occurrences = [
      // Previous week Dec 1..7: 2 completed, 5 missed -> ~28.6%
      _occ(1, '2026-12-01', HabitOccurrenceStatus.completed, 20),
      _occ(1, '2026-12-02', HabitOccurrenceStatus.completed, 20),
      // Current week Dec 8..14: 6 completed, 0 missed, Dec 14 pending -> 100%
      for (var day = 8; day <= 13; day++)
        _occ(1, '2026-12-${day.toString().padLeft(2, '0')}',
            HabitOccurrenceStatus.completed, 20),
    ];

    final snapshot = AnalyticsEngine.compute(
      range: range,
      today: today,
      habits: [habit],
      occurrences: occurrences,
      pausesByHabit: const {},
      tasks: const [],
    );

    expect(
      snapshot.combinedOverview.periodComparison.direction,
      TrendDirection.improving,
    );
    expect(snapshot.combinedOverview.periodComparison.hasPreviousData, isTrue);
    expect(snapshot.combinedOverview.periodComparison.deltaPoints!, greaterThan(50));
  });

  test('heatmap distinguishes empty off-days from scheduled-but-incomplete', () {
    final today = DateTime(2026, 12, 22);
    // Weekday-only habit starting Mon Dec 14.
    final habit = _habit(
      id: 1,
      title: 'Deep Work',
      scheduleType: HabitScheduleType.weekdays,
      startDate: '2026-12-14',
    );
    final occurrences = [
      _occ(1, '2026-12-14', HabitOccurrenceStatus.completed, 60),
      // Dec 15 (Tue) missed!
    ];
    final tasks = [
      _task(
        id: 1,
        title: 'Clean desk',
        scheduledDate: '2026-12-14',
        createdAt: DateTime(2026, 12, 14),
        completedAt: DateTime(2026, 12, 14, 17),
        status: TaskStatus.completed,
        priority: TaskPriority.low,
      ),
    ];

    final heatmap = AnalyticsEngine.computeHeatmap(
      today: today,
      habits: [habit],
      occurrences: occurrences,
      pausesByHabit: const {},
      tasks: tasks,
    );

    final dec14 = heatmap['2026-12-14']!;
    expect(dec14.completedHabits, 1);
    expect(dec14.completedTasks, 1);
    expect(dec14.intensityLevel, 2);

    final dec15 = heatmap['2026-12-15']!;
    expect(dec15.hasScheduledButIncomplete, isTrue);
    expect(dec15.intensityLevel, 0);

    // Saturday Dec 19 -> unscheduled, NOT incomplete!
    final dec19 = heatmap['2026-12-19']!;
    expect(dec19.scheduledHabits, 0);
    expect(dec19.hasScheduledButIncomplete, isFalse);
    expect(dec19.intensityLevel, 0);
  });

  test('live AnalyticsRepository stream updates when habits or tasks change', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final habitRepo = HabitRepository(db);
    final taskRepo = TaskRepository(db);
    final analyticsRepo = AnalyticsRepository(db);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final range = AnalyticsDateRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    );

    final first = await analyticsRepo
        .watchInsights(range: range, today: today)
        .first;
    expect(first.habitSummary.totalScheduled, 0);
    expect(first.taskSummary.completedInPeriod, 0);

    final habitId = await habitRepo.createHabit(
      HabitDraft(
        title: 'Walk',
        scheduleType: HabitScheduleType.daily,
        targetDurationMinutes: 30,
        startDate: today,
      ),
      today: today,
    );
    await habitRepo.recordOccurrenceStatus(
      habitId: habitId,
      date: today,
      status: HabitOccurrenceStatus.completed,
    );
    final taskId = await taskRepo.createTask(
      TaskDraft(
        title: 'Submit form',
        scheduledDate: today,
        estimatedDurationMinutes: 20,
      ),
    );
    await taskRepo.completeTask(taskId);

    final updated = await analyticsRepo
        .watchInsights(range: range, today: today)
        .first;
    expect(updated.habitSummary.completed, 1);
    expect(updated.habitSummary.totalActualMinutes, 30);
    expect(updated.taskSummary.completedInPeriod, 1);
    expect(updated.taskSummary.totalEstimatedMinutes, 20);

    await db.close();
  });

  testWidgets('Insights screen renders range selectors, sections, and heatmap', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final today = DateTime(2026, 12, 22);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentDateProvider.overrideWithValue(today),
        ],
        child: const MaterialApp(home: InsightsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['7D', '30D', 'Month', '3M', 'Year', 'Custom']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Combined overview'), findsOneWidget);
    expect(find.text('Your Insights'), findsOneWidget);
    expect(find.text('Habit analytics'), findsOneWidget);

    await tester.tap(find.text('30D'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last 30 days'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(db.close);
  });
}

HabitDefinition _habit({
  required int id,
  required String title,
  required HabitScheduleType scheduleType,
  Set<int> customWeekdays = const {},
  required String startDate,
  int? targetDurationMinutes,
}) {
  final now = DateTime(2026, 12, 1);
  return HabitDefinition(
    id: id,
    title: title,
    description: '',
    scheduleType: scheduleType,
    customWeekdays: customWeekdays,
    targetDurationMinutes: targetDurationMinutes,
    isPaused: false,
    isArchived: false,
    startDate: startDate,
    createdAt: now,
    updatedAt: now,
  );
}

HabitOccurrenceRecord _occ(
  int habitId,
  String date,
  HabitOccurrenceStatus status,
  int minutes,
) {
  return HabitOccurrenceRecord(
    habitId: habitId,
    occurrenceDate: date,
    status: status,
    actualDurationMinutes: minutes,
  );
}

TaskItem _task({
  required int id,
  required String title,
  String? categoryName,
  required String scheduledDate,
  required DateTime createdAt,
  DateTime? completedAt,
  required TaskStatus status,
  required TaskPriority priority,
  int? estimatedMinutes,
}) {
  return TaskItem(
    id: id,
    title: title,
    description: '',
    categoryName: categoryName,
    scheduledDate: scheduledDate,
    priority: priority,
    status: status,
    estimatedDurationMinutes: estimatedMinutes,
    completedAt: completedAt,
    createdAt: createdAt,
    updatedAt: completedAt ?? createdAt,
  );
}
