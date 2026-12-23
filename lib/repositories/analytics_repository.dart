import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/analytics_models.dart';
import '../models/dashboard_summary.dart';
import '../models/focus_models.dart';
import '../models/habit_models.dart';
import '../models/task_models.dart';
import '../services/analytics_engine.dart';

/// Read-only analytics repository backed by Drift queries and [AnalyticsEngine].
///
/// Never mutates historical habit or task records.
class AnalyticsRepository {
  AnalyticsRepository(this._database);

  final AppDatabase _database;

  Stream<InsightsSnapshot> watchInsights({
    required AnalyticsDateRange range,
    required DateTime today,
  }) {
    final normalizedToday = DateFormatting.dateOnly(today);
    final prevRange = range.previousPeriod();
    final heatmapStart = DateFormatting.addDays(normalizedToday, -364);
    final lowerBoundIso = _minIso(prevRange.startIso, DateFormatting.toIsoDate(heatmapStart));

    final controller = StreamController<InsightsSnapshot>();

    List<Habit> habits = const [];
    List<Category> categories = const [];
    List<HabitOccurrence> occurrences = const [];
    List<HabitPauseInterval> pauses = const [];
    List<Task> tasks = const [];
    List<FocusSession> focusSessions = const [];

    var hasHabits = false;
    var hasCategories = false;
    var hasOccurrences = false;
    var hasPauses = false;
    var hasTasks = false;
    var hasFocus = false;

    void emit() {
      if (!hasHabits ||
          !hasCategories ||
          !hasOccurrences ||
          !hasPauses ||
          !hasTasks ||
          !hasFocus ||
          controller.isClosed) {
        return;
      }

      final habitCatNames = <int, String>{};
      final taskCatNames = <int, String>{};
      for (final cat in categories) {
        if (cat.scope == 'habit') {
          habitCatNames[cat.id] = cat.name;
        } else if (cat.scope == 'task') {
          taskCatNames[cat.id] = cat.name;
        }
      }

      final habitModels = habits
          .map(
            (row) => HabitDefinition(
              id: row.id,
              title: row.title,
              description: row.description,
              categoryId: row.categoryId,
              categoryName:
                  row.categoryId != null ? habitCatNames[row.categoryId!] : null,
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
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
              pausedAt: row.pausedAt,
              archivedAt: row.archivedAt,
            ),
          )
          .toList();

      final occModels = occurrences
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
      for (final row in pauses) {
        pausesByHabit
            .putIfAbsent(row.habitId, () => [])
            .add(HabitPauseWindow(startDate: row.startDate, endDate: row.endDate));
      }

      final taskModels = tasks
          .map(
            (row) => TaskItem(
              id: row.id,
              title: row.title,
              description: row.description,
              categoryId: row.categoryId,
              categoryName:
                  row.categoryId != null ? taskCatNames[row.categoryId!] : null,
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

      final focusModels = focusSessions
          .map(
            (row) => FocusSessionRecord(
              id: row.id,
              sessionKey: row.sessionKey,
              sessionType: FocusSessionType.fromStorage(row.sessionType),
              status: FocusSessionStatus.fromStorage(row.status),
              startTimestamp: row.startTimestamp,
              endTimestamp: row.endTimestamp,
              plannedDurationSeconds: row.plannedDurationSeconds,
              actualFocusedSeconds: row.actualFocusedSeconds,
              lastResumedAt: row.lastResumedAt,
              accumulatedSeconds: row.accumulatedSeconds,
              linkedHabitId: row.linkedHabitId,
              linkedTaskId: row.linkedTaskId,
              notes: row.notes,
            ),
          )
          .toList();

      controller.add(
        AnalyticsEngine.compute(
          range: range,
          today: normalizedToday,
          habits: habitModels,
          occurrences: occModels,
          pausesByHabit: pausesByHabit,
          tasks: taskModels,
          focusSessions: focusModels,
        ),
      );
    }

    final habitsSub = _database.select(_database.habits).watch().listen(
      (rows) {
        habits = rows;
        hasHabits = true;
        emit();
      },
      onError: controller.addError,
    );

    final categoriesSub = _database.select(_database.categories).watch().listen(
      (rows) {
        categories = rows;
        hasCategories = true;
        emit();
      },
      onError: controller.addError,
    );

    final occQuery = _database.select(_database.habitOccurrences)
      ..where((t) => t.occurrenceDate.isBiggerOrEqualValue(lowerBoundIso));
    final occSub = occQuery.watch().listen(
      (rows) {
        occurrences = rows;
        hasOccurrences = true;
        emit();
      },
      onError: controller.addError,
    );

    final pausesSub = _database
        .select(_database.habitPauseIntervals)
        .watch()
        .listen(
          (rows) {
            pauses = rows;
            hasPauses = true;
            emit();
          },
          onError: controller.addError,
        );

    final tasksSub = _database.select(_database.tasks).watch().listen(
      (rows) {
        tasks = rows;
        hasTasks = true;
        emit();
      },
      onError: controller.addError,
    );

    final focusSub = _database
        .select(_database.focusSessions)
        .watch()
        .listen(
          (rows) {
            focusSessions = rows;
            hasFocus = true;
            emit();
          },
          onError: controller.addError,
        );

    controller.onCancel = () async {
      await habitsSub.cancel();
      await categoriesSub.cancel();
      await occSub.cancel();
      await pausesSub.cancel();
      await tasksSub.cancel();
      await focusSub.cancel();
    };

    return controller.stream;
  }

  String _minIso(String a, String b) => a.compareTo(b) <= 0 ? a : b;
}
