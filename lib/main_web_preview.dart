import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'models/analytics_models.dart';
import 'models/app_theme_mode.dart';
import 'models/dashboard_summary.dart';
import 'models/diary_models.dart';
import 'models/focus_models.dart';
import 'models/habit_analytics.dart';
import 'models/habit_models.dart';
import 'models/notification_models.dart';
import 'models/task_models.dart';
import 'providers/analytics_provider.dart';
import 'providers/database_provider.dart';
import 'providers/diary_providers.dart';
import 'providers/focus_providers.dart';
import 'providers/notification_providers.dart';
import 'providers/security_provider.dart';
import 'repositories/analytics_repository.dart';
import 'repositories/diary_repository.dart';
import 'repositories/focus_repository.dart';
import 'repositories/habit_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/task_repository.dart';
import 'services/analytics_engine.dart';
import 'services/backup_service.dart';
import 'services/encryption_service.dart';
import 'services/offline_speech_service.dart';
import 'services/secure_storage_service.dart';

/// Browser-only UI preview entrypoint.
///
/// Android Studio / Android SDK is not yet installed on this machine, so this
/// entrypoint lets you preview the exact DayForge Material 3 UI in Chrome
/// using in-memory repositories (zero fake sample data, live habit CRUD &
/// theme switching). The production Android entrypoint remains `lib/main.dart`
/// backed by Drift SQLite.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final settingsRepo = _InMemorySettingsRepository();
  final habitRepo = _InMemoryHabitRepository();
  final taskRepo = _InMemoryTaskRepository();
  final focusRepo = _InMemoryFocusRepository(habitRepo, taskRepo);
  final diaryRepo = _InMemoryDiaryRepository();
  runApp(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settingsRepo),
        habitRepositoryProvider.overrideWithValue(habitRepo),
        taskRepositoryProvider.overrideWithValue(taskRepo),
        focusRepositoryProvider.overrideWithValue(focusRepo),
        diaryRepositoryProvider.overrideWithValue(diaryRepo),
        offlineSpeechServiceProvider.overrideWithValue(
          const UnsupportedOfflineSpeechService(),
        ),
        analyticsRepositoryProvider.overrideWithValue(
          _InMemoryAnalyticsRepository(habitRepo, taskRepo, focusRepo),
        ),
        notificationControllerProvider.overrideWith(
          (ref) => _WebPreviewNotificationController(ref, settingsRepo),
        ),
        secureStorageServiceProvider.overrideWithValue(
          InMemorySecureKeyValueStore(),
        ),
        backupServiceProvider.overrideWithValue(
          const UnsupportedWebBackupService(),
        ),
        databaseEncryptionStatusProvider.overrideWith(
          (_) async => const UnencryptedDatabaseService(),
        ),
      ],
      child: const DayForgeApp(),
    ),
  );
}

class _WebPreviewNotificationController extends NotificationController {
  _WebPreviewNotificationController(super.ref, this._settings);

  final _InMemorySettingsRepository _settings;

  @override
  Future<void> savePreferences(NotificationPreferences preferences) {
    return _settings.saveNotificationPreferences(preferences);
  }

  @override
  Future<void> reconcileAll({DateTime? nowOverride}) async {}

  @override
  Future<void> sendTestNotification() async {}
}

class _InMemorySettingsRepository implements SettingsRepository {
  AppThemePreference _preference = AppThemePreference.dark;
  NotificationPreferences _notificationPrefs = NotificationPreferences.defaults;
  FocusTimerPreferences _focusPrefs = FocusTimerPreferences.defaults;
  final _themeController = StreamController<AppThemePreference>.broadcast();
  final _notifController =
      StreamController<NotificationPreferences>.broadcast();
  final _focusController = StreamController<FocusTimerPreferences>.broadcast();

  @override
  Future<AppThemePreference> readThemePreference() async => _preference;

  @override
  Future<void> saveThemePreference(AppThemePreference preference) async {
    _preference = preference;
    _themeController.add(preference);
  }

  @override
  Stream<AppThemePreference> watchThemePreference() async* {
    yield _preference;
    yield* _themeController.stream;
  }

  @override
  Stream<NotificationPreferences> watchNotificationPreferences() async* {
    yield _notificationPrefs;
    yield* _notifController.stream;
  }

  @override
  Future<NotificationPreferences> readNotificationPreferences() async =>
      _notificationPrefs;

  @override
  Future<void> saveNotificationPreferences(
    NotificationPreferences preferences,
  ) async {
    _notificationPrefs = preferences;
    _notifController.add(preferences);
  }

  @override
  Stream<FocusTimerPreferences> watchFocusTimerPreferences() async* {
    yield _focusPrefs;
    yield* _focusController.stream;
  }

  @override
  Future<FocusTimerPreferences> readFocusTimerPreferences() async =>
      _focusPrefs;

  @override
  Future<void> saveFocusTimerPreferences(
    FocusTimerPreferences preferences,
  ) async {
    _focusPrefs = preferences;
    _focusController.add(preferences);
  }
}

class _InMemoryHabitRepository implements HabitRepository {
  final _changeController = StreamController<int>.broadcast();
  int _version = 0;
  int _nextHabitId = 1;
  int _nextCategoryId = 1;
  int _nextOccurrenceId = 1;

  final List<HabitCategoryItem> _categories = [];
  final List<HabitDefinition> _habits = [];
  final Map<String, HabitOccurrenceRecord> _occurrences = {};
  final Map<int, List<HabitPauseWindow>> _pauses = {};

  void _notify() {
    _version++;
    _changeController.add(_version);
  }

  String _occKey(int habitId, String isoDate) => '$habitId::$isoDate';

  Stream<T> _reactive<T>(T Function() build) async* {
    yield build();
    await for (final _ in _changeController.stream) {
      yield build();
    }
  }

  String? _categoryName(int? id) {
    if (id == null) return null;
    for (final cat in _categories) {
      if (cat.id == id) return cat.name;
    }
    return null;
  }

  @override
  Stream<List<HabitCategoryItem>> watchCategories() {
    return _reactive(() => List.unmodifiable(_categories));
  }

  @override
  Stream<HabitOverview> watchOverviewForDate(DateTime date) {
    final iso = DateFormatting.toIsoDate(date);
    return _reactive(() {
      var active = 0;
      var paused = 0;
      var scheduled = 0;
      var completed = 0;
      var partial = 0;
      for (final habit in _habits) {
        if (habit.isArchived) continue;
        if (habit.isPaused) {
          paused++;
        } else {
          active++;
        }
        final pauses = _pauses[habit.id] ?? const [];
        if (!habit.isPaused &&
            HabitScheduleEngine.isScheduledOnDate(
              habit: habit,
              date: date,
              pauseWindows: pauses,
            )) {
          scheduled++;
        }
        final occ = _occurrences[_occKey(habit.id, iso)];
        if (occ?.status == HabitOccurrenceStatus.completed) completed++;
        if (occ?.status == HabitOccurrenceStatus.partial) partial++;
      }
      return HabitOverview(
        activeHabits: active,
        pausedHabits: paused,
        scheduledToday: scheduled,
        completedToday: completed,
        partialToday: partial,
      );
    });
  }

  @override
  Stream<List<ScheduledHabitEntry>> watchTodayScheduledHabits(DateTime today) {
    final iso = DateFormatting.toIsoDate(today);
    return _reactive(() {
      final result = <ScheduledHabitEntry>[];
      for (final habit in _habits) {
        if (habit.isArchived || habit.isPaused) continue;
        final pauses = _pauses[habit.id] ?? const [];
        if (!HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: today,
          pauseWindows: pauses,
        )) {
          continue;
        }
        result.add(
          ScheduledHabitEntry(
            habit: habit,
            occurrence: _occurrences[_occKey(habit.id, iso)],
            isScheduledOnDate: true,
            isPausedOnDate: false,
          ),
        );
      }
      result.sort(
        (a, b) => a.habit.title.toLowerCase().compareTo(
              b.habit.title.toLowerCase(),
            ),
      );
      return result;
    });
  }

  @override
  Stream<List<ScheduledHabitEntry>> watchFilteredHabits({
    required HabitFilter filter,
    required DateTime today,
  }) {
    final iso = DateFormatting.toIsoDate(today);
    return _reactive(() {
      final result = <ScheduledHabitEntry>[];
      for (final habit in _habits) {
        final match = switch (filter) {
          HabitFilter.all => !habit.isArchived,
          HabitFilter.active => !habit.isArchived && !habit.isPaused,
          HabitFilter.paused => !habit.isArchived && habit.isPaused,
          HabitFilter.archived => habit.isArchived,
        };
        if (!match) continue;
        final pauses = _pauses[habit.id] ?? const [];
        final pausedToday =
            habit.isPaused || HabitScheduleEngine.isPausedOnDate(pauses, today);
        result.add(
          ScheduledHabitEntry(
            habit: habit,
            occurrence: _occurrences[_occKey(habit.id, iso)],
            isScheduledOnDate: HabitScheduleEngine.isScheduledOnDate(
              habit: habit,
              date: today,
              pauseWindows: pauses,
            ),
            isPausedOnDate: pausedToday,
          ),
        );
      }
      result.sort(
        (a, b) => a.habit.title.toLowerCase().compareTo(
              b.habit.title.toLowerCase(),
            ),
      );
      return result;
    });
  }

  @override
  Stream<HabitDetailData?> watchHabitDetail({
    required int habitId,
    required DateTime today,
  }) {
    return _reactive(() {
      HabitDefinition? habit;
      for (final candidate in _habits) {
        if (candidate.id == habitId) {
          habit = candidate;
          break;
        }
      }
      if (habit == null) return null;
      final pauses = _pauses[habitId] ?? const [];
      final records = _occurrences.values
          .where((o) => o.habitId == habitId)
          .toList();
      final byDate = {for (final r in records) r.occurrenceDate: r};
      final recent = records.toList()
        ..sort((a, b) => b.occurrenceDate.compareTo(a.occurrenceDate));
      return HabitDetailData(
        habit: habit,
        stats: HabitScheduleEngine.computeStats(
          habit: habit,
          occurrences: records,
          pauseWindows: pauses,
          today: today,
        ),
        occurrencesByDate: byDate,
        pauseWindows: pauses,
        recentHistory: recent,
      );
    });
  }

  @override
  Future<HabitCategoryItem> createCategory({
    required String name,
    String? colorHex,
  }) async {
    final trimmed = name.trim();
    for (final existing in _categories) {
      if (existing.name == trimmed) return existing;
    }
    final created = HabitCategoryItem(
      id: _nextCategoryId++,
      name: trimmed,
      colorHex: colorHex,
    );
    _categories.add(created);
    _categories.sort((a, b) => a.name.compareTo(b.name));
    _notify();
    return created;
  }

  @override
  Future<int> createHabit(HabitDraft draft, {DateTime? today}) async {
    final now = DateTime.now();
    final id = _nextHabitId++;
    final habit = HabitDefinition(
      id: id,
      title: draft.title.trim(),
      description: draft.description.trim(),
      categoryId: draft.categoryId,
      categoryName: _categoryName(draft.categoryId),
      scheduleType: draft.scheduleType,
      customWeekdays: Set.unmodifiable(draft.customWeekdays),
      targetDurationMinutes: draft.targetDurationMinutes == 0
          ? null
          : draft.targetDurationMinutes,
      isPaused: false,
      isArchived: false,
      startDate: DateFormatting.toIsoDate(draft.startDate),
      endDate: draft.endDate != null
          ? DateFormatting.toIsoDate(draft.endDate!)
          : null,
      reminderHour: draft.reminderHour,
      reminderMinute: draft.reminderMinute,
      createdAt: now,
      updatedAt: now,
    );
    _habits.add(habit);
    _notify();
    return id;
  }

  @override
  Future<void> updateHabit({
    required int habitId,
    required HabitDraft draft,
    DateTime? today,
  }) async {
    final idx = _habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;
    final old = _habits[idx];
    _habits[idx] = HabitDefinition(
      id: old.id,
      title: draft.title.trim(),
      description: draft.description.trim(),
      categoryId: draft.categoryId,
      categoryName: _categoryName(draft.categoryId),
      scheduleType: draft.scheduleType,
      customWeekdays: Set.unmodifiable(draft.customWeekdays),
      targetDurationMinutes: draft.targetDurationMinutes == 0
          ? null
          : draft.targetDurationMinutes,
      isPaused: old.isPaused,
      isArchived: old.isArchived,
      startDate: DateFormatting.toIsoDate(draft.startDate),
      endDate: draft.endDate != null
          ? DateFormatting.toIsoDate(draft.endDate!)
          : null,
      reminderHour: draft.reminderHour,
      reminderMinute: draft.reminderMinute,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      pausedAt: old.pausedAt,
      archivedAt: old.archivedAt,
    );
    _notify();
  }

  @override
  Future<void> pauseHabit({
    required int habitId,
    required DateTime onDate,
  }) async {
    final idx = _habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;
    final old = _habits[idx];
    _habits[idx] = HabitDefinition(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduleType: old.scheduleType,
      customWeekdays: old.customWeekdays,
      targetDurationMinutes: old.targetDurationMinutes,
      isPaused: true,
      isArchived: old.isArchived,
      startDate: old.startDate,
      endDate: old.endDate,
      reminderHour: old.reminderHour,
      reminderMinute: old.reminderMinute,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      pausedAt: DateTime.now(),
      archivedAt: old.archivedAt,
    );
    _pauses.putIfAbsent(habitId, () => []).add(
          HabitPauseWindow(startDate: DateFormatting.toIsoDate(onDate)),
        );
    _notify();
  }

  @override
  Future<void> resumeHabit({
    required int habitId,
    required DateTime onDate,
  }) async {
    final idx = _habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;
    final old = _habits[idx];
    _habits[idx] = HabitDefinition(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduleType: old.scheduleType,
      customWeekdays: old.customWeekdays,
      targetDurationMinutes: old.targetDurationMinutes,
      isPaused: false,
      isArchived: old.isArchived,
      startDate: old.startDate,
      endDate: old.endDate,
      reminderHour: old.reminderHour,
      reminderMinute: old.reminderMinute,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      archivedAt: old.archivedAt,
    );
    final resumeIso = DateFormatting.toIsoDate(onDate);
    final prevIso = DateFormatting.toIsoDate(DateFormatting.addDays(onDate, -1));
    final list = _pauses[habitId];
    if (list != null) {
      final updated = <HabitPauseWindow>[];
      for (final window in list) {
        if (window.endDate == null) {
          if (window.startDate.compareTo(resumeIso) < 0) {
            updated.add(
              HabitPauseWindow(startDate: window.startDate, endDate: prevIso),
            );
          }
        } else {
          updated.add(window);
        }
      }
      _pauses[habitId] = updated;
    }
    _notify();
  }

  @override
  Future<void> archiveHabit({required int habitId}) async {
    final idx = _habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;
    final old = _habits[idx];
    _habits[idx] = HabitDefinition(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduleType: old.scheduleType,
      customWeekdays: old.customWeekdays,
      targetDurationMinutes: old.targetDurationMinutes,
      isPaused: old.isPaused,
      isArchived: true,
      startDate: old.startDate,
      endDate: old.endDate,
      reminderHour: old.reminderHour,
      reminderMinute: old.reminderMinute,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      pausedAt: old.pausedAt,
      archivedAt: DateTime.now(),
    );
    _notify();
  }

  @override
  Future<void> unarchiveHabit({required int habitId}) async {
    final idx = _habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;
    final old = _habits[idx];
    _habits[idx] = HabitDefinition(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduleType: old.scheduleType,
      customWeekdays: old.customWeekdays,
      targetDurationMinutes: old.targetDurationMinutes,
      isPaused: old.isPaused,
      isArchived: false,
      startDate: old.startDate,
      endDate: old.endDate,
      reminderHour: old.reminderHour,
      reminderMinute: old.reminderMinute,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      pausedAt: old.pausedAt,
    );
    _notify();
  }

  @override
  Future<void> deleteHabit({required int habitId}) async {
    _habits.removeWhere((h) => h.id == habitId);
    _pauses.remove(habitId);
    _occurrences.removeWhere((_, value) => value.habitId == habitId);
    _notify();
  }

  @override
  Future<void> ensureOccurrencesForDate({
    required DateTime date,
    required DateTime today,
  }) async {}

  @override
  Future<int> markOverduePendingAsMissed({required DateTime today}) async => 0;

  @override
  Future<void> recordOccurrenceStatus({
    required int habitId,
    required DateTime date,
    required HabitOccurrenceStatus status,
    int? actualDurationMinutes,
    String notes = '',
  }) async {
    final iso = DateFormatting.toIsoDate(date);
    final habit = _habits.firstWhere((h) => h.id == habitId);
    final actual = switch (status) {
      HabitOccurrenceStatus.completed =>
        actualDurationMinutes ?? habit.targetDurationMinutes,
      HabitOccurrenceStatus.partial => actualDurationMinutes ?? 0,
      _ => actualDurationMinutes,
    };
    final now = DateTime.now();
    _occurrences[_occKey(habitId, iso)] = HabitOccurrenceRecord(
      id: _nextOccurrenceId++,
      habitId: habitId,
      occurrenceDate: iso,
      status: status,
      actualDurationMinutes: actual,
      completionRatio: HabitScheduleEngine.calculateCompletionRatio(
        status: status,
        actualMinutes: actual,
        targetMinutes: habit.targetDurationMinutes,
      ),
      notes: notes,
      completedAt: status == HabitOccurrenceStatus.completed ? now : null,
      recordedAt: now,
    );
    _notify();
  }
}

class _InMemoryTaskRepository implements TaskRepository {
  final _changeController = StreamController<int>.broadcast();
  int _version = 0;
  int _nextTaskId = 1;
  int _nextCategoryId = 1;
  int _nextSubtaskId = 1;

  final List<TaskCategoryItem> _categories = [];
  final List<TaskItem> _tasks = [];

  void _notify() {
    _version++;
    _changeController.add(_version);
  }

  Stream<T> _reactive<T>(T Function() build) async* {
    yield build();
    await for (final _ in _changeController.stream) {
      yield build();
    }
  }

  String? _categoryName(int? id) {
    if (id == null) return null;
    for (final cat in _categories) {
      if (cat.id == id) return cat.name;
    }
    return null;
  }

  @override
  Stream<List<TaskCategoryItem>> watchCategories() {
    return _reactive(() => List.unmodifiable(_categories));
  }

  @override
  Stream<TaskOverview> watchOverviewForDate(DateTime date) {
    final isoDate = DateFormatting.toIsoDate(date);
    return _reactive(() {
      var scheduledToday = 0;
      var pendingToday = 0;
      var inProgressToday = 0;
      var completedToday = 0;
      var overdueCount = 0;
      var totalEstimatedMinutesToday = 0;

      for (final task in _tasks) {
        if (task.scheduledDate == isoDate) {
          if (task.status != TaskStatus.cancelled) {
            scheduledToday++;
            totalEstimatedMinutesToday += task.estimatedDurationMinutes ?? 0;
          }
          if (task.status == TaskStatus.pending) pendingToday++;
          if (task.status == TaskStatus.inProgress) inProgressToday++;
          if (task.status == TaskStatus.completed) completedToday++;
        } else if (task.scheduledDate.compareTo(isoDate) < 0 &&
            task.status.isOpen) {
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

  @override
  Stream<TaskBoardData> watchBoard({
    required DateTime selectedDate,
    required DateTime today,
    required TaskFilter filter,
  }) {
    final selectedIso = DateFormatting.toIsoDate(selectedDate);
    final todayIso = DateFormatting.toIsoDate(today);
    return _reactive(() {
      final overdue = <TaskItem>[];
      final dateTasks = <TaskItem>[];
      final upcoming = <TaskItem>[];
      final completed = <TaskItem>[];

      for (final item in _tasks) {
        if (!filter.matches(item.status)) continue;
        if (item.status == TaskStatus.completed) {
          completed.add(item);
          if (item.scheduledDate == selectedIso) dateTasks.add(item);
          continue;
        }
        if (item.scheduledDate == selectedIso) {
          dateTasks.add(item);
        } else if (item.scheduledDate.compareTo(todayIso) < 0 &&
            item.status.isOpen) {
          overdue.add(item);
        } else if (item.scheduledDate.compareTo(selectedIso) > 0) {
          upcoming.add(item);
        }
      }

      return TaskBoardData(
        selectedDate: DateFormatting.dateOnly(selectedDate),
        today: DateFormatting.dateOnly(today),
        overdueTasks: overdue,
        dateTasks: dateTasks,
        upcomingTasks: upcoming,
        completedTasks: completed,
      );
    });
  }

  @override
  Stream<TaskItem?> watchTaskDetail(int taskId) {
    return _reactive(() {
      for (final task in _tasks) {
        if (task.id == taskId) return task;
      }
      return null;
    });
  }

  @override
  Future<TaskCategoryItem> createCategory({
    required String name,
    String? colorHex,
  }) async {
    final trimmed = name.trim();
    for (final existing in _categories) {
      if (existing.name == trimmed) return existing;
    }
    final created = TaskCategoryItem(
      id: _nextCategoryId++,
      name: trimmed,
      colorHex: colorHex,
    );
    _categories.add(created);
    _categories.sort((a, b) => a.name.compareTo(b.name));
    _notify();
    return created;
  }

  @override
  Future<int> createTask(TaskDraft draft) async {
    final now = DateTime.now();
    final id = _nextTaskId++;
    final subtasks = <TaskSubtaskItem>[
      for (var i = 0; i < draft.subtasks.length; i++)
        TaskSubtaskItem(
          id: _nextSubtaskId++,
          taskId: id,
          title: draft.subtasks[i].title.trim(),
          isCompleted: draft.subtasks[i].isCompleted,
          sortOrder: i,
        ),
    ];
    _tasks.add(
      TaskItem(
        id: id,
        title: draft.title.trim(),
        description: draft.description.trim(),
        categoryId: draft.categoryId,
        categoryName: _categoryName(draft.categoryId),
        scheduledDate: DateFormatting.toIsoDate(draft.scheduledDate),
        deadline: draft.deadline,
        priority: draft.priority,
        status: draft.status,
        estimatedDurationMinutes: draft.estimatedDurationMinutes == 0
            ? null
            : draft.estimatedDurationMinutes,
        subtasks: subtasks,
        completedAt: draft.status == TaskStatus.completed ? now : null,
        createdAt: now,
        updatedAt: now,
      ),
    );
    _notify();
    return id;
  }

  @override
  Future<void> updateTask({
    required int taskId,
    required TaskDraft draft,
  }) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    final old = _tasks[idx];
    final now = DateTime.now();
    final subtasks = <TaskSubtaskItem>[
      for (var i = 0; i < draft.subtasks.length; i++)
        TaskSubtaskItem(
          id: draft.subtasks[i].id ?? _nextSubtaskId++,
          taskId: taskId,
          title: draft.subtasks[i].title.trim(),
          isCompleted: draft.subtasks[i].isCompleted,
          sortOrder: i,
        ),
    ];
    _tasks[idx] = TaskItem(
      id: taskId,
      title: draft.title.trim(),
      description: draft.description.trim(),
      categoryId: draft.categoryId,
      categoryName: _categoryName(draft.categoryId),
      scheduledDate: DateFormatting.toIsoDate(draft.scheduledDate),
      deadline: draft.deadline,
      priority: draft.priority,
      status: draft.status,
      estimatedDurationMinutes: draft.estimatedDurationMinutes == 0
          ? null
          : draft.estimatedDurationMinutes,
      subtasks: subtasks,
      completedAt: draft.status == TaskStatus.completed
          ? (old.completedAt ?? now)
          : null,
      createdAt: old.createdAt,
      updatedAt: now,
    );
    _notify();
  }

  @override
  Future<void> setTaskStatus({
    required int taskId,
    required TaskStatus status,
  }) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    final old = _tasks[idx];
    final now = DateTime.now();
    _tasks[idx] = TaskItem(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduledDate: old.scheduledDate,
      deadline: old.deadline,
      priority: old.priority,
      status: status,
      estimatedDurationMinutes: old.estimatedDurationMinutes,
      subtasks: old.subtasks,
      completedAt: status == TaskStatus.completed ? now : null,
      createdAt: old.createdAt,
      updatedAt: now,
    );
    _notify();
  }

  @override
  Future<void> completeTask(int taskId) =>
      setTaskStatus(taskId: taskId, status: TaskStatus.completed);

  @override
  Future<void> reopenTask(int taskId) =>
      setTaskStatus(taskId: taskId, status: TaskStatus.pending);

  @override
  Future<void> changePriority({
    required int taskId,
    required TaskPriority priority,
  }) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    final old = _tasks[idx];
    _tasks[idx] = TaskItem(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduledDate: old.scheduledDate,
      deadline: old.deadline,
      priority: priority,
      status: old.status,
      estimatedDurationMinutes: old.estimatedDurationMinutes,
      subtasks: old.subtasks,
      completedAt: old.completedAt,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _notify();
  }

  @override
  Future<void> rescheduleTask({
    required int taskId,
    required DateTime newDate,
    DateTime? newDeadline,
    bool updateDeadline = false,
  }) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    final old = _tasks[idx];
    _tasks[idx] = TaskItem(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduledDate: DateFormatting.toIsoDate(newDate),
      deadline: updateDeadline ? newDeadline : old.deadline,
      priority: old.priority,
      status: old.status,
      estimatedDurationMinutes: old.estimatedDurationMinutes,
      subtasks: old.subtasks,
      completedAt: old.completedAt,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _notify();
  }

  @override
  Future<int> addSubtask({
    required int taskId,
    required String title,
  }) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return -1;
    final old = _tasks[idx];
    final id = _nextSubtaskId++;
    final updated = [
      ...old.subtasks,
      TaskSubtaskItem(
        id: id,
        taskId: taskId,
        title: title.trim(),
        isCompleted: false,
        sortOrder: old.subtasks.length,
      ),
    ];
    _tasks[idx] = TaskItem(
      id: old.id,
      title: old.title,
      description: old.description,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      scheduledDate: old.scheduledDate,
      deadline: old.deadline,
      priority: old.priority,
      status: old.status,
      estimatedDurationMinutes: old.estimatedDurationMinutes,
      subtasks: updated,
      completedAt: old.completedAt,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _notify();
    return id;
  }

  @override
  Future<void> toggleSubtask({
    required int subtaskId,
    required bool isCompleted,
  }) async {
    for (var i = 0; i < _tasks.length; i++) {
      final old = _tasks[i];
      final subIdx = old.subtasks.indexWhere((s) => s.id == subtaskId);
      if (subIdx < 0) continue;
      final updated = [...old.subtasks];
      final target = updated[subIdx];
      updated[subIdx] = TaskSubtaskItem(
        id: target.id,
        taskId: target.taskId,
        title: target.title,
        isCompleted: isCompleted,
        sortOrder: target.sortOrder,
      );
      _tasks[i] = TaskItem(
        id: old.id,
        title: old.title,
        description: old.description,
        categoryId: old.categoryId,
        categoryName: old.categoryName,
        scheduledDate: old.scheduledDate,
        deadline: old.deadline,
        priority: old.priority,
        status: old.status,
        estimatedDurationMinutes: old.estimatedDurationMinutes,
        subtasks: updated,
        completedAt: old.completedAt,
        createdAt: old.createdAt,
        updatedAt: DateTime.now(),
      );
      _notify();
      return;
    }
  }

  @override
  Future<void> deleteSubtask(int subtaskId) async {
    for (var i = 0; i < _tasks.length; i++) {
      final old = _tasks[i];
      if (!old.subtasks.any((s) => s.id == subtaskId)) continue;
      final updated = old.subtasks.where((s) => s.id != subtaskId).toList();
      _tasks[i] = TaskItem(
        id: old.id,
        title: old.title,
        description: old.description,
        categoryId: old.categoryId,
        categoryName: old.categoryName,
        scheduledDate: old.scheduledDate,
        deadline: old.deadline,
        priority: old.priority,
        status: old.status,
        estimatedDurationMinutes: old.estimatedDurationMinutes,
        subtasks: updated,
        completedAt: old.completedAt,
        createdAt: old.createdAt,
        updatedAt: DateTime.now(),
      );
      _notify();
      return;
    }
  }

  @override
  Future<void> deleteTask(int taskId) async {
    _tasks.removeWhere((t) => t.id == taskId);
    _notify();
  }
}

class _InMemoryFocusRepository implements FocusRepository {
  _InMemoryFocusRepository(this._habits, this._tasks);

  final _InMemoryHabitRepository _habits;
  final _InMemoryTaskRepository _tasks;
  final _changeController = StreamController<int>.broadcast();
  final List<FocusSessionRecord> _sessions = [];
  int _nextId = 1;
  int _version = 0;

  void _notify() {
    _version++;
    _changeController.add(_version);
  }

  String? _habitTitle(int? id) {
    if (id == null) return null;
    for (final h in _habits._habits) {
      if (h.id == id) return h.title;
    }
    return null;
  }

  String? _taskTitle(int? id) {
    if (id == null) return null;
    for (final t in _tasks._tasks) {
      if (t.id == id) return t.title;
    }
    return null;
  }

  Stream<T> _reactive<T>(T Function() build) async* {
    yield build();
    await for (final _ in _changeController.stream) {
      yield build();
    }
  }

  @override
  Stream<FocusSessionRecord?> watchActiveSession() {
    return _reactive(() {
      for (final s in _sessions.reversed) {
        if (s.status.isActive) return s;
      }
      return null;
    });
  }

  @override
  Stream<List<FocusSessionRecord>> watchRecentSessions({int limit = 25}) {
    return _reactive(() => _sessions.reversed.take(limit).toList());
  }

  @override
  Future<int> countCompletedFocusSessionsToday(DateTime today) async {
    final start = DateTime(today.year, today.month, today.day);
    final end = start.add(const Duration(days: 1));
    return _sessions
        .where(
          (s) =>
              s.sessionType == FocusSessionType.focus &&
              s.status == FocusSessionStatus.completed &&
              !s.startTimestamp.isBefore(start) &&
              s.startTimestamp.isBefore(end),
        )
        .length;
  }

  @override
  Future<FocusSessionRecord> startSession({
    required String sessionKey,
    required FocusSessionType sessionType,
    required int plannedDurationSeconds,
    required DateTime now,
    int? linkedHabitId,
    int? linkedTaskId,
    String notes = '',
  }) async {
    for (final existing in _sessions) {
      if (existing.sessionKey == sessionKey) return existing;
    }
    final record = FocusSessionRecord(
      id: _nextId++,
      sessionKey: sessionKey,
      sessionType: sessionType,
      status: FocusSessionStatus.running,
      startTimestamp: now,
      plannedDurationSeconds: plannedDurationSeconds,
      actualFocusedSeconds: 0,
      lastResumedAt: now,
      accumulatedSeconds: 0,
      linkedHabitId: linkedHabitId,
      linkedHabitTitle: _habitTitle(linkedHabitId),
      linkedTaskId: linkedTaskId,
      linkedTaskTitle: _taskTitle(linkedTaskId),
      notes: notes,
    );
    _sessions.add(record);
    _notify();
    return record;
  }

  @override
  Future<FocusSessionRecord?> pauseSession({
    required int sessionId,
    required DateTime now,
  }) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return null;
    final old = _sessions[idx];
    final extra = old.lastResumedAt != null
        ? now.difference(old.lastResumedAt!).inSeconds
        : 0;
    final accrued = (old.accumulatedSeconds + (extra > 0 ? extra : 0))
        .clamp(0, old.plannedDurationSeconds);
    final updated = FocusSessionRecord(
      id: old.id,
      sessionKey: old.sessionKey,
      sessionType: old.sessionType,
      status: FocusSessionStatus.paused,
      startTimestamp: old.startTimestamp,
      plannedDurationSeconds: old.plannedDurationSeconds,
      actualFocusedSeconds: 0,
      accumulatedSeconds: accrued,
      linkedHabitId: old.linkedHabitId,
      linkedHabitTitle: old.linkedHabitTitle,
      linkedTaskId: old.linkedTaskId,
      linkedTaskTitle: old.linkedTaskTitle,
      notes: old.notes,
    );
    _sessions[idx] = updated;
    _notify();
    return updated;
  }

  @override
  Future<FocusSessionRecord?> resumeSession({
    required int sessionId,
    required DateTime now,
  }) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return null;
    final old = _sessions[idx];
    final updated = FocusSessionRecord(
      id: old.id,
      sessionKey: old.sessionKey,
      sessionType: old.sessionType,
      status: FocusSessionStatus.running,
      startTimestamp: old.startTimestamp,
      plannedDurationSeconds: old.plannedDurationSeconds,
      actualFocusedSeconds: 0,
      lastResumedAt: now,
      accumulatedSeconds: old.accumulatedSeconds,
      linkedHabitId: old.linkedHabitId,
      linkedHabitTitle: old.linkedHabitTitle,
      linkedTaskId: old.linkedTaskId,
      linkedTaskTitle: old.linkedTaskTitle,
      notes: old.notes,
    );
    _sessions[idx] = updated;
    _notify();
    return updated;
  }

  @override
  Future<FocusSessionRecord?> completeSession({
    required int sessionId,
    required DateTime now,
  }) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return null;
    final old = _sessions[idx];
    final updated = FocusSessionRecord(
      id: old.id,
      sessionKey: old.sessionKey,
      sessionType: old.sessionType,
      status: FocusSessionStatus.completed,
      startTimestamp: old.startTimestamp,
      endTimestamp: now,
      plannedDurationSeconds: old.plannedDurationSeconds,
      actualFocusedSeconds: old.sessionType == FocusSessionType.focus
          ? old.plannedDurationSeconds
          : 0,
      accumulatedSeconds: old.plannedDurationSeconds,
      linkedHabitId: old.linkedHabitId,
      linkedHabitTitle: old.linkedHabitTitle,
      linkedTaskId: old.linkedTaskId,
      linkedTaskTitle: old.linkedTaskTitle,
      notes: old.notes,
    );
    _sessions[idx] = updated;
    _notify();
    return updated;
  }

  @override
  Future<void> cancelSession({
    required int sessionId,
    required DateTime now,
    bool markInterrupted = false,
  }) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return;
    final old = _sessions[idx];
    _sessions[idx] = FocusSessionRecord(
      id: old.id,
      sessionKey: old.sessionKey,
      sessionType: old.sessionType,
      status: markInterrupted
          ? FocusSessionStatus.interrupted
          : FocusSessionStatus.cancelled,
      startTimestamp: old.startTimestamp,
      endTimestamp: now,
      plannedDurationSeconds: old.plannedDurationSeconds,
      actualFocusedSeconds: 0,
      accumulatedSeconds: old.accumulatedSeconds,
      linkedHabitId: old.linkedHabitId,
      linkedHabitTitle: old.linkedHabitTitle,
      linkedTaskId: old.linkedTaskId,
      linkedTaskTitle: old.linkedTaskTitle,
      notes: old.notes,
    );
    _notify();
  }

  @override
  Future<FocusSessionRecord?> recoverActiveSession({
    required DateTime now,
  }) async {
    for (final s in _sessions.reversed) {
      if (s.status.isActive) {
        if (s.status == FocusSessionStatus.running &&
            s.remainingSecondsAt(now) == 0) {
          return completeSession(sessionId: s.id, now: now);
        }
        return s;
      }
    }
    return null;
  }
}

class _InMemoryAnalyticsRepository implements AnalyticsRepository {
  _InMemoryAnalyticsRepository(this._habits, this._tasks, this._focus);

  final _InMemoryHabitRepository _habits;
  final _InMemoryTaskRepository _tasks;
  final _InMemoryFocusRepository _focus;

  @override
  Stream<InsightsSnapshot> watchInsights({
    required AnalyticsDateRange range,
    required DateTime today,
  }) {
    final controller = StreamController<InsightsSnapshot>();

    void emit() {
      if (controller.isClosed) return;
      controller.add(
        AnalyticsEngine.compute(
          range: range,
          today: today,
          habits: List.unmodifiable(_habits._habits),
          occurrences: _habits._occurrences.values.toList(),
          pausesByHabit: Map.unmodifiable(_habits._pauses),
          tasks: List.unmodifiable(_tasks._tasks),
          focusSessions: List.unmodifiable(_focus._sessions),
        ),
      );
    }

    final habitSub = _habits._changeController.stream.listen((_) => emit());
    final taskSub = _tasks._changeController.stream.listen((_) => emit());
    final focusSub = _focus._changeController.stream.listen((_) => emit());
    emit();

    controller.onCancel = () async {
      await habitSub.cancel();
      await taskSub.cancel();
      await focusSub.cancel();
    };

    return controller.stream;
  }
}

class _InMemoryDiaryRepository implements DiaryRepository {
  int _nextId = 1;
  final List<DiaryEntry> _entries = [];
  final _changeController = StreamController<void>.broadcast();

  List<DiaryEntry> _filtered(String query) {
    final trimmed = query.trim().toLowerCase();
    final items = trimmed.isEmpty
        ? List<DiaryEntry>.from(_entries)
        : _entries
              .where(
                (e) =>
                    e.title.toLowerCase().contains(trimmed) ||
                    e.content.toLowerCase().contains(trimmed),
              )
              .toList();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Stream<List<DiaryEntry>> watchEntries({String query = ''}) {
    final controller = StreamController<List<DiaryEntry>>();
    void emit() {
      if (!controller.isClosed) controller.add(_filtered(query));
    }

    final sub = _changeController.stream.listen((_) => emit());
    emit();
    controller.onCancel = sub.cancel;
    return controller.stream;
  }

  @override
  Stream<DiaryEntry?> watchEntryById(int id) {
    final controller = StreamController<DiaryEntry?>();
    void emit() {
      if (controller.isClosed) return;
      final match = _entries.where((e) => e.id == id);
      controller.add(match.isEmpty ? null : match.first);
    }

    final sub = _changeController.stream.listen((_) => emit());
    emit();
    controller.onCancel = sub.cancel;
    return controller.stream;
  }

  @override
  Future<List<DiaryEntry>> getAllEntries() async => _filtered('');

  @override
  Future<int> createEntry(DiaryDraft draft, {DateTime? now}) async {
    final content = draft.content.trimRight();
    final explicitTitle = draft.title.trim();
    if (explicitTitle.isEmpty && content.trim().isEmpty) {
      throw ArgumentError('Write a few words or add a title before saving.');
    }
    final ts = now ?? DateTime.now();
    final entry = DiaryEntry(
      id: _nextId++,
      title: DiaryTitleGenerator.deriveTitle(
        title: explicitTitle,
        content: content,
      ),
      content: content,
      mood: draft.mood,
      createdAt: ts,
      updatedAt: ts,
    );
    _entries.add(entry);
    _changeController.add(null);
    return entry.id;
  }

  @override
  Future<bool> updateEntry({
    required int id,
    required DiaryDraft draft,
    DateTime? now,
  }) async {
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return false;
    final content = draft.content.trimRight();
    final explicitTitle = draft.title.trim();
    if (explicitTitle.isEmpty && content.trim().isEmpty) {
      throw ArgumentError('A diary entry cannot be completely empty.');
    }
    final existing = _entries[idx];
    _entries[idx] = DiaryEntry(
      id: existing.id,
      title: DiaryTitleGenerator.deriveTitle(
        title: explicitTitle,
        content: content,
      ),
      content: content,
      mood: draft.mood,
      createdAt: existing.createdAt,
      updatedAt: now ?? DateTime.now(),
    );
    _changeController.add(null);
    return true;
  }

  @override
  Future<bool> deleteEntry(int id) async {
    final before = _entries.length;
    _entries.removeWhere((e) => e.id == id);
    final removed = _entries.length < before;
    if (removed) _changeController.add(null);
    return removed;
  }
}
