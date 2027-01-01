import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/analytics_models.dart';
import 'package:dayforge/models/focus_models.dart';
import 'package:dayforge/models/habit_models.dart';
import 'package:dayforge/models/notification_models.dart';
import 'package:dayforge/models/task_models.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/providers/focus_providers.dart';
import 'package:dayforge/providers/services_provider.dart';
import 'package:dayforge/repositories/focus_repository.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/repositories/settings_repository.dart';
import 'package:dayforge/repositories/task_repository.dart';
import 'package:dayforge/screens/focus_timer_screen.dart';
import 'package:dayforge/services/analytics_engine.dart';
import 'package:dayforge/services/notification_scheduler.dart';
import 'package:dayforge/services/notification_service.dart';

class _FakeNotificationBackend implements NotificationBackend {
  final Map<int, ScheduledNotificationSpec> scheduled = {};
  final List<int> cancelled = [];
  int scheduleCalls = 0;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<NotificationPermissionState> checkPermission() async =>
      NotificationPermissionState.granted;

  @override
  Future<NotificationPermissionState> requestPermission() async =>
      NotificationPermissionState.granted;

  @override
  Future<List<int>> getPendingIds() async => scheduled.keys.toList();

  @override
  Future<void> schedule(ScheduledNotificationSpec spec) async {
    scheduleCalls++;
    scheduled[spec.id] = spec;
  }

  @override
  Future<void> showNow({
    required int id,
    required String channelId,
    required String title,
    required String body,
    String? payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async => scheduled.clear();
}

void main() {
  test(
    'habit reminder plan respects weekdays, active period, paused, archived, '
    'completed/skipped, and per-habit toggle',
    () {
      // Monday Dec 21, 2026 at 09:00 local.
      final now = DateTime(2026, 12, 21, 9, 0);
      final javaHabit = _habit(
        id: 1,
        title: 'Java Learning',
        scheduleType: HabitScheduleType.custom,
        customWeekdays: const {
          DateTime.monday,
          DateTime.tuesday,
          DateTime.wednesday,
          DateTime.thursday,
          DateTime.friday,
          DateTime.saturday,
        },
        startDate: '2026-12-21',
        endDate: '2026-12-27',
        reminderHour: 20,
        reminderMinute: 0,
      );
      final archivedHabit = _habit(
        id: 2,
        title: 'Archived Habit',
        scheduleType: HabitScheduleType.daily,
        startDate: '2026-12-01',
        reminderHour: 19,
        reminderMinute: 0,
        isArchived: true,
      );
      final disabledHabit = _habit(
        id: 3,
        title: 'Disabled Reminder',
        scheduleType: HabitScheduleType.daily,
        startDate: '2026-12-21',
        reminderHour: 18,
        reminderMinute: 0,
        reminderEnabled: false,
      );

      final plan = NotificationPlanBuilder.buildDesiredPlan(
        now: now,
        preferences: NotificationPreferences.defaults,
        habits: [javaHabit, archivedHabit, disabledHabit],
        occurrences: const [
          // Monday Dec 21 already completed -> skip reminder today.
          HabitOccurrenceRecord(
            habitId: 1,
            occurrenceDate: '2026-12-21',
            status: HabitOccurrenceStatus.completed,
          ),
          // Tuesday Dec 22 skipped -> skip reminder.
          HabitOccurrenceRecord(
            habitId: 1,
            occurrenceDate: '2026-12-22',
            status: HabitOccurrenceStatus.skipped,
          ),
        ],
        pausesByHabit: const {
          // Wednesday Dec 23 paused -> no reminder.
          1: [HabitPauseWindow(startDate: '2026-12-23', endDate: '2026-12-23')],
        },
        tasks: const [],
        horizonDays: 10,
      );

      // Should only schedule Thu Dec 24, Fri Dec 25, Sat Dec 26 (Sun Dec 27 off).
      final scheduledDates = plan
          .map((s) => s.scheduledAt.day)
          .toList();
      expect(scheduledDates, [24, 25, 26]);
      expect(plan.every((s) => s.title == 'Java Learning'), isTrue);
    },
  );

  test(
    'task deadline reminders exclude completed/cancelled/overdue and respect '
    'per-task timing override',
    () {
      final now = DateTime(2026, 12, 22, 10, 0);
      final tasks = [
        _task(
          id: 1,
          title: 'Active default reminder',
          deadline: DateTime(2026, 12, 22, 14, 0),
          status: TaskStatus.pending,
        ),
        _task(
          id: 2,
          title: 'Custom 1h reminder',
          deadline: DateTime(2026, 12, 22, 15, 0),
          reminderMinutesBefore: 60,
          status: TaskStatus.inProgress,
        ),
        _task(
          id: 3,
          title: 'Reminder off',
          deadline: DateTime(2026, 12, 22, 16, 0),
          reminderMinutesBefore: TaskReminderTiming.disabled,
          status: TaskStatus.pending,
        ),
        _task(
          id: 4,
          title: 'Completed task',
          deadline: DateTime(2026, 12, 22, 17, 0),
          status: TaskStatus.completed,
        ),
        _task(
          id: 5,
          title: 'Cancelled task',
          deadline: DateTime(2026, 12, 22, 18, 0),
          status: TaskStatus.cancelled,
        ),
        _task(
          id: 6,
          title: 'Overdue passed reminder',
          deadline: DateTime(2026, 12, 22, 10, 10), // 30m before = 09:40 < now
          status: TaskStatus.pending,
        ),
      ];

      final plan = NotificationPlanBuilder.buildDesiredPlan(
        now: now,
        preferences: const NotificationPreferences(
          defaultTaskReminderMinutes: 30,
        ),
        habits: const [],
        occurrences: const [],
        pausesByHabit: const {},
        tasks: tasks,
      );

      expect(plan.length, 2);
      expect(plan[0].title, 'Active default reminder');
      expect(plan[0].scheduledAt, DateTime(2026, 12, 22, 13, 30));
      expect(plan[1].title, 'Custom 1h reminder');
      expect(plan[1].scheduledAt, DateTime(2026, 12, 22, 14, 0));
    },
  );

  test(
    'NotificationReconciler prevents duplicates and cancels stale alarms '
    'after edit/delete',
    () async {
      final backend = _FakeNotificationBackend();
      final reconciler = NotificationReconciler(backend);

      final specA = ScheduledNotificationSpec(
        id: NotificationIds.forTask(10),
        channelId: NotificationIds.taskChannelId,
        title: 'Task A',
        body: 'Due soon',
        scheduledAt: DateTime(2026, 12, 22, 15, 0),
      );
      final specB = ScheduledNotificationSpec(
        id: NotificationIds.forTask(11),
        channelId: NotificationIds.taskChannelId,
        title: 'Task B',
        body: 'Due soon',
        scheduledAt: DateTime(2026, 12, 22, 16, 0),
      );

      await reconciler.reconcile([specA, specB]);
      expect(backend.scheduled.length, 2);

      // Re-run with same plan -> still 2 unique IDs (no duplicates).
      await reconciler.reconcile([specA, specB]);
      expect(backend.scheduled.length, 2);

      // Remove Task A -> reconciler cancels only Task A.
      await reconciler.reconcile([specB]);
      expect(backend.scheduled.keys.toList(), [specB.id]);
      expect(backend.cancelled, contains(specA.id));
    },
  );

  test(
    'focus timer start, pause, resume, reset, background accuracy, and recovery',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeNotifications = _FakeNotificationBackend();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(fakeNotifications),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final controller = container.read(focusTimerControllerProvider.notifier);
      final t0 = DateTime(2026, 12, 22, 10, 0, 0);

      // Start 25-min focus session.
      await controller.start(nowOverride: t0);
      expect(container.read(focusTimerControllerProvider).isRunning, isTrue);

      // Simulate 5 minutes passing while app is backgrounded.
      await controller.syncWithClock(
        nowOverride: t0.add(const Duration(minutes: 5)),
      );
      expect(
        container.read(focusTimerControllerProvider).remainingSeconds,
        20 * 60,
      );

      // Pause at +5m, wait 10m paused -> remaining stays 20m!
      await controller.pause(nowOverride: t0.add(const Duration(minutes: 5)));
      expect(container.read(focusTimerControllerProvider).isPaused, isTrue);
      expect(
        container.read(focusTimerControllerProvider).remainingSeconds,
        20 * 60,
      );

      // Resume at +15m and complete after +20m more (+35m total wall clock).
      await controller.resume(nowOverride: t0.add(const Duration(minutes: 15)));
      await controller.syncWithClock(
        nowOverride: t0.add(const Duration(minutes: 35)),
      );
      expect(
        container.read(focusTimerControllerProvider).hasActiveSession,
        isFalse,
      );
      expect(
        container.read(focusTimerControllerProvider).completedFocusCycleCount,
        1,
      );
      expect(
        container.read(focusTimerControllerProvider).selectedType,
        FocusSessionType.shortBreak,
      );

      // Start another focus session and recover after simulated restart mid-run.
      controller.selectSessionType(FocusSessionType.focus);
      await controller.start(nowOverride: t0.add(const Duration(hours: 1)));
      final recovered = await container
          .read(focusRepositoryProvider)
          .recoverActiveSession(
            now: t0.add(const Duration(hours: 1, minutes: 10)),
          );
      expect(recovered, isNotNull);
      expect(recovered!.remainingSecondsAt(
        t0.add(const Duration(hours: 1, minutes: 10)),
      ), 15 * 60);

      // Reset cancels active session without recording focus time.
      await controller.reset(
        nowOverride: t0.add(const Duration(hours: 1, minutes: 11)),
      );
      expect(
        container.read(focusTimerControllerProvider).hasActiveSession,
        isFalse,
      );
    },
  );

  test(
    'focus analytics counts only completed focus sessions without '
    'double-counting manual habit duration',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final habitRepo = HabitRepository(db);
      final taskRepo = TaskRepository(db);
      final focusRepo = FocusRepository(db);
      final today = DateTime(2026, 12, 22);

      final habitId = await habitRepo.createHabit(
        HabitDraft(
          title: 'Java Learning',
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 60,
          startDate: today,
        ),
        today: today,
      );
      // Manually log 60m habit completion.
      await habitRepo.recordOccurrenceStatus(
        habitId: habitId,
        date: today,
        status: HabitOccurrenceStatus.completed,
        actualDurationMinutes: 60,
      );

      final taskId = await taskRepo.createTask(
        TaskDraft(title: 'AI/ML Project', scheduledDate: today),
      );

      // Completed 25m focus session linked to habit.
      final s1 = await focusRepo.startSession(
        sessionKey: 'k1',
        sessionType: FocusSessionType.focus,
        plannedDurationSeconds: 25 * 60,
        now: DateTime(2026, 12, 22, 9, 0),
        linkedHabitId: habitId,
      );
      await focusRepo.completeSession(
        sessionId: s1.id,
        now: DateTime(2026, 12, 22, 9, 25),
      );

      // Completed 50m focus session linked to task.
      final s2 = await focusRepo.startSession(
        sessionKey: 'k2',
        sessionType: FocusSessionType.focus,
        plannedDurationSeconds: 50 * 60,
        now: DateTime(2026, 12, 22, 10, 0),
        linkedTaskId: taskId,
      );
      await focusRepo.completeSession(
        sessionId: s2.id,
        now: DateTime(2026, 12, 22, 10, 50),
      );

      // Cancelled focus session & completed short break -> both excluded!
      final s3 = await focusRepo.startSession(
        sessionKey: 'k3',
        sessionType: FocusSessionType.focus,
        plannedDurationSeconds: 30 * 60,
        now: DateTime(2026, 12, 22, 11, 0),
      );
      await focusRepo.cancelSession(
        sessionId: s3.id,
        now: DateTime(2026, 12, 22, 11, 5),
      );
      final s4 = await focusRepo.startSession(
        sessionKey: 'k4',
        sessionType: FocusSessionType.shortBreak,
        plannedDurationSeconds: 5 * 60,
        now: DateTime(2026, 12, 22, 11, 10),
      );
      await focusRepo.completeSession(
        sessionId: s4.id,
        now: DateTime(2026, 12, 22, 11, 15),
      );

      final detail = await habitRepo
          .watchHabitDetail(habitId: habitId, today: today)
          .first;
      final taskItem = await taskRepo.watchTaskDetail(taskId).first;
      final recentSessions = await focusRepo.watchRecentSessions().first;

      final snapshot = AnalyticsEngine.compute(
        range: AnalyticsDateRange(start: today, end: today),
        today: today,
        habits: [detail!.habit],
        occurrences: detail.occurrencesByDate.values.toList(),
        pausesByHabit: const {},
        tasks: [taskItem!],
        focusSessions: recentSessions,
      );

      // Manual habit time stays 60m; focus time stays strictly 75m (25+50).
      expect(snapshot.habitSummary.totalActualMinutes, 60);
      expect(snapshot.focusSummary.totalFocusedMinutes, 75);
      expect(snapshot.focusSummary.completedSessionCount, 2);
      expect(snapshot.focusSummary.minutesByHabit['Java Learning'], 25);
      expect(snapshot.focusSummary.minutesByTask['AI/ML Project'], 50);

      // Timer does NOT auto-complete linked task.
      expect(taskItem.status, TaskStatus.pending);

      await db.close();
    },
  );

  testWidgets('FocusTimerScreen renders modes, countdown, and controls', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider
              .overrideWithValue(_FakeNotificationBackend()),
        ],
        child: const MaterialApp(home: FocusTimerScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Focus Timer'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Short Break'), findsOneWidget);
    expect(find.text('Long Break'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(db.close);
  });

  test(
    'hideSensitiveContent replaces habit and task titles/bodies with generic '
    'text while preserving schedules and persists in SettingsRepository',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final settingsRepo = SettingsRepository(db);

      expect(
        (await settingsRepo.readNotificationPreferences())
            .hideSensitiveContent,
        isFalse,
      );

      final privacyPrefs = const NotificationPreferences(
        hideSensitiveContent: true,
        defaultTaskReminderMinutes: 30,
      );
      await settingsRepo.saveNotificationPreferences(privacyPrefs);
      final reloaded = await settingsRepo.readNotificationPreferences();
      expect(reloaded.hideSensitiveContent, isTrue);

      final now = DateTime(2026, 12, 22, 9, 0);
      final plan = NotificationPlanBuilder.buildDesiredPlan(
        now: now,
        preferences: reloaded,
        habits: [
          _habit(
            id: 7,
            title: 'Private Therapy Journal',
            scheduleType: HabitScheduleType.daily,
            startDate: '2026-12-22',
            reminderHour: 20,
            reminderMinute: 0,
          ),
        ],
        occurrences: const [],
        pausesByHabit: const {},
        tasks: [
          _task(
            id: 9,
            title: 'Confidential Tax Filing',
            deadline: DateTime(2026, 12, 22, 18, 0),
            status: TaskStatus.pending,
          ),
        ],
        horizonDays: 1,
      );

      expect(plan.length, 2);
      final taskSpec = plan.firstWhere((s) => s.id == NotificationIds.forTask(9));
      final habitSpec = plan.firstWhere(
        (s) => s.id == NotificationIds.forHabitDate(7, DateTime(2026, 12, 22)),
      );

      expect(taskSpec.title, 'DayForge Task Reminder');
      expect(taskSpec.body, 'You have an upcoming task deadline.');
      expect(taskSpec.scheduledAt, DateTime(2026, 12, 22, 17, 30));
      expect(taskSpec.payload, 'task:9');
      expect(taskSpec.title.contains('Confidential'), isFalse);

      expect(habitSpec.title, 'DayForge Habit Reminder');
      expect(habitSpec.body, 'You have a scheduled habit waiting.');
      expect(habitSpec.scheduledAt, DateTime(2026, 12, 22, 20, 0));
      expect(habitSpec.payload, 'habit:7:2026-12-22');
      expect(habitSpec.title.contains('Therapy'), isFalse);
    },
  );
}

HabitDefinition _habit({
  required int id,
  required String title,
  required HabitScheduleType scheduleType,
  Set<int> customWeekdays = const {},
  required String startDate,
  String? endDate,
  int? reminderHour,
  int? reminderMinute,
  bool reminderEnabled = true,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 12, 20);
  return HabitDefinition(
    id: id,
    title: title,
    description: '',
    scheduleType: scheduleType,
    customWeekdays: customWeekdays,
    isPaused: false,
    isArchived: isArchived,
    startDate: startDate,
    endDate: endDate,
    reminderHour: reminderHour,
    reminderMinute: reminderMinute,
    reminderEnabled: reminderEnabled,
    createdAt: now,
    updatedAt: now,
  );
}

TaskItem _task({
  required int id,
  required String title,
  required DateTime deadline,
  int? reminderMinutesBefore,
  required TaskStatus status,
}) {
  final now = DateTime(2026, 12, 22, 8, 0);
  return TaskItem(
    id: id,
    title: title,
    description: '',
    scheduledDate: '2026-12-22',
    deadline: deadline,
    reminderMinutesBefore: reminderMinutesBefore,
    priority: TaskPriority.medium,
    status: status,
    createdAt: now,
    updatedAt: now,
  );
}
