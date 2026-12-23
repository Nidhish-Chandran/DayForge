import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/habit_models.dart';
import '../models/notification_models.dart';
import '../models/task_models.dart';
import '../services/notification_scheduler.dart';
import '../services/notification_service.dart';
import 'database_provider.dart';
import 'services_provider.dart';

/// Persisted notification preferences backed by `app_settings`.
final notificationPreferencesProvider =
    StreamProvider<NotificationPreferences>((ref) {
      return ref.watch(settingsRepositoryProvider).watchNotificationPreferences();
    });

/// Exposes live platform notification permission state.
class NotificationPermissionNotifier
    extends AsyncNotifier<NotificationPermissionState> {
  @override
  Future<NotificationPermissionState> build() async {
    return ref.watch(notificationServiceProvider).checkPermission();
  }

  Future<void> refresh() async {
    state = AsyncData(
      await ref.read(notificationServiceProvider).checkPermission(),
    );
  }

  Future<NotificationPermissionState> request() async {
    final result = await ref.read(notificationServiceProvider).requestPermission();
    state = AsyncData(result);
    return result;
  }
}

final notificationPermissionProvider = AsyncNotifierProvider<
  NotificationPermissionNotifier,
  NotificationPermissionState
>(NotificationPermissionNotifier.new);

/// Controller for notification settings mutations, test alerts, and full
/// reconciliation against current Drift records.
class NotificationController {
  NotificationController(this._ref);

  final Ref _ref;

  NotificationBackend get _backend => _ref.read(notificationServiceProvider);

  Future<void> savePreferences(NotificationPreferences preferences) async {
    await _ref
        .read(settingsRepositoryProvider)
        .saveNotificationPreferences(preferences);
    await reconcileAll();
  }

  Future<void> sendTestNotification() async {
    await _backend.showNow(
      id: NotificationIds.testNotificationId,
      channelId: NotificationIds.testChannelId,
      title: 'DayForge Test Notification',
      body: 'Local notifications are active on this device.',
      payload: 'test',
    );
  }

  /// Reconciles all habit and task reminders against the current local state.
  Future<void> reconcileAll({DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final db = _ref.read(appDatabaseProvider);
    final prefs = await _ref
        .read(settingsRepositoryProvider)
        .readNotificationPreferences();

    final habitRows = await db.select(db.habits).get();
    final occRows = await db.select(db.habitOccurrences).get();
    final pauseRows = await db.select(db.habitPauseIntervals).get();
    final taskRows = await db.select(db.tasks).get();

    final habits = habitRows
        .map(
          (row) => HabitDefinition(
            id: row.id,
            title: row.title,
            description: row.description,
            categoryId: row.categoryId,
            scheduleType: HabitScheduleType.fromStorage(row.scheduleType),
            customWeekdays:
                HabitScheduleConfig.fromJsonString(row.scheduleConfigJson)
                    .weekdays,
            targetDurationMinutes: row.targetDurationMinutes,
            isPaused: row.isPaused,
            isArchived: row.isArchived,
            startDate: row.startDate,
            endDate: row.endDate,
            reminderHour: row.reminderHour,
            reminderMinute: row.reminderMinute,
            reminderEnabled: row.reminderEnabled,
            createdAt: row.createdAt,
            updatedAt: row.updatedAt,
            pausedAt: row.pausedAt,
            archivedAt: row.archivedAt,
          ),
        )
        .toList();

    final occurrences = occRows
        .map(
          (row) => HabitOccurrenceRecord(
            id: row.id,
            habitId: row.habitId,
            occurrenceDate: row.occurrenceDate,
            status: HabitOccurrenceStatus.fromStorage(row.status),
            actualDurationMinutes: row.actualDurationMinutes,
            completionRatio: row.completionRatio,
            notes: row.notes,
            completedAt: row.completedAt,
            recordedAt: row.recordedAt,
          ),
        )
        .toList();

    final pausesByHabit = <int, List<HabitPauseWindow>>{};
    for (final row in pauseRows) {
      pausesByHabit
          .putIfAbsent(row.habitId, () => [])
          .add(HabitPauseWindow(startDate: row.startDate, endDate: row.endDate));
    }

    final tasks = taskRows
        .map(
          (row) => TaskItem(
            id: row.id,
            title: row.title,
            description: row.description,
            categoryId: row.categoryId,
            scheduledDate: row.scheduledDate,
            deadline: row.deadline,
            reminderMinutesBefore: row.reminderMinutesBefore,
            priority: TaskPriority.fromStorage(row.priority),
            status: TaskStatus.fromStorage(row.status),
            estimatedDurationMinutes: row.estimatedDurationMinutes,
            completedAt: row.completedAt,
            createdAt: row.createdAt,
            updatedAt: row.updatedAt,
          ),
        )
        .toList();

    final desired = NotificationPlanBuilder.buildDesiredPlan(
      now: now,
      preferences: prefs,
      habits: habits,
      occurrences: occurrences,
      pausesByHabit: pausesByHabit,
      tasks: tasks,
    );

    await NotificationReconciler(_backend).reconcile(desired);
  }
}

final notificationControllerProvider = Provider<NotificationController>((ref) {
  return NotificationController(ref);
});
