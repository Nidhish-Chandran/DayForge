import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/dashboard_summary.dart';
import '../models/habit_analytics.dart';
import '../models/habit_models.dart';

/// Data access layer strictly for recurring habits, pause intervals, habit
/// categories, and per-date occurrences.
///
/// Deletion policy: [deleteHabit] permanently removes the habit definition AND
/// all of its historical occurrence and pause records (`ON DELETE CASCADE`).
/// Callers should offer [archiveHabit] as a non-destructive alternative.
class HabitRepository {
  HabitRepository(this._database);

  static const String categoryScope = 'habit';

  final AppDatabase _database;

  // ---------------------------------------------------------------------------
  // Mapping helpers
  // ---------------------------------------------------------------------------

  HabitDefinition _mapHabit(
    Habit row,
    Map<int, String> categoryNames,
  ) {
    final config = HabitScheduleConfig.fromJsonString(row.scheduleConfigJson);
    return HabitDefinition(
      id: row.id,
      title: row.title,
      description: row.description,
      categoryId: row.categoryId,
      categoryName: row.categoryId != null ? categoryNames[row.categoryId!] : null,
      scheduleType: HabitScheduleType.fromStorage(row.scheduleType),
      customWeekdays: config.weekdays,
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
    );
  }

  HabitOccurrenceRecord _mapOccurrence(HabitOccurrence row) {
    return HabitOccurrenceRecord(
      id: row.id,
      habitId: row.habitId,
      occurrenceDate: row.occurrenceDate,
      status: HabitOccurrenceStatus.fromStorage(row.status),
      actualDurationMinutes: row.actualDurationMinutes,
      completionRatio: row.completionRatio,
      notes: row.notes,
      completedAt: row.completedAt,
      recordedAt: row.recordedAt,
    );
  }

  HabitPauseWindow _mapPause(HabitPauseInterval row) {
    return HabitPauseWindow(
      startDate: row.startDate,
      endDate: row.endDate,
    );
  }

  Map<int, List<HabitPauseWindow>> _groupPauses(
    List<HabitPauseInterval> rows,
  ) {
    final grouped = <int, List<HabitPauseWindow>>{};
    for (final row in rows) {
      grouped.putIfAbsent(row.habitId, () => []).add(_mapPause(row));
    }
    return grouped;
  }

  Map<int, String> _categoryNameMap(List<Category> rows) {
    return {
      for (final row in rows) row.id: row.name,
    };
  }

  /// Watches combined habit tables and emits whenever any of them changes.
  Stream<_HabitSnapshot> _watchSnapshot() {
    final controller = StreamController<_HabitSnapshot>();

    List<Habit> habits = const [];
    List<Category> categories = const [];
    List<HabitOccurrence> occurrences = const [];
    List<HabitPauseInterval> pauses = const [];

    var hasHabits = false;
    var hasCategories = false;
    var hasOccurrences = false;
    var hasPauses = false;

    void emit() {
      if (!hasHabits ||
          !hasCategories ||
          !hasOccurrences ||
          !hasPauses ||
          controller.isClosed) {
        return;
      }
      controller.add(
        _HabitSnapshot(
          habits: habits,
          categories: categories,
          occurrences: occurrences,
          pauses: pauses,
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

    final occurrencesSub = _database
        .select(_database.habitOccurrences)
        .watch()
        .listen(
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

    controller.onCancel = () async {
      await habitsSub.cancel();
      await categoriesSub.cancel();
      await occurrencesSub.cancel();
      await pausesSub.cancel();
    };

    return controller.stream;
  }

  // ---------------------------------------------------------------------------
  // Streams
  // ---------------------------------------------------------------------------

  Stream<List<HabitCategoryItem>> watchCategories() {
    final query = _database.select(_database.categories)
      ..where((t) => t.scope.equals(categoryScope))
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.watch().map(
      (rows) => rows
          .map(
            (row) => HabitCategoryItem(
              id: row.id,
              name: row.name,
              colorHex: row.colorHex,
            ),
          )
          .toList(),
    );
  }

  Stream<HabitOverview> watchOverviewForDate(DateTime date) {
    final isoDate = DateFormatting.toIsoDate(date);
    return _watchSnapshot().map((snapshot) {
      final categoryNames = _categoryNameMap(snapshot.categories);
      final pausesByHabit = _groupPauses(snapshot.pauses);
      final todayOccurrences = <int, HabitOccurrenceRecord>{};
      for (final row in snapshot.occurrences) {
        if (row.occurrenceDate == isoDate) {
          todayOccurrences[row.habitId] = _mapOccurrence(row);
        }
      }

      var activeHabits = 0;
      var pausedHabits = 0;
      var scheduledToday = 0;
      var completedToday = 0;
      var partialToday = 0;

      for (final row in snapshot.habits) {
        final habit = _mapHabit(row, categoryNames);
        if (habit.isArchived) {
          continue;
        }
        if (habit.isPaused) {
          pausedHabits++;
        } else {
          activeHabits++;
        }
        final pauses = pausesByHabit[habit.id] ?? const [];
        final isScheduled = !habit.isPaused &&
            HabitScheduleEngine.isScheduledOnDate(
              habit: habit,
              date: date,
              pauseWindows: pauses,
            );
        if (isScheduled) {
          scheduledToday++;
        }
        final occurrence = todayOccurrences[habit.id];
        if (occurrence != null) {
          if (occurrence.status == HabitOccurrenceStatus.completed) {
            completedToday++;
          } else if (occurrence.status == HabitOccurrenceStatus.partial) {
            partialToday++;
          }
        }
      }

      return HabitOverview(
        activeHabits: activeHabits,
        pausedHabits: pausedHabits,
        scheduledToday: scheduledToday,
        completedToday: completedToday,
        partialToday: partialToday,
      );
    });
  }

  Stream<List<ScheduledHabitEntry>> watchTodayScheduledHabits(DateTime today) {
    final isoDate = DateFormatting.toIsoDate(today);
    return _watchSnapshot().map((snapshot) {
      final categoryNames = _categoryNameMap(snapshot.categories);
      final pausesByHabit = _groupPauses(snapshot.pauses);
      final todayOccurrences = <int, HabitOccurrenceRecord>{};
      for (final row in snapshot.occurrences) {
        if (row.occurrenceDate == isoDate) {
          todayOccurrences[row.habitId] = _mapOccurrence(row);
        }
      }

      final entries = <ScheduledHabitEntry>[];
      for (final row in snapshot.habits) {
        final habit = _mapHabit(row, categoryNames);
        if (habit.isArchived || habit.isPaused) {
          continue;
        }
        final pauses = pausesByHabit[habit.id] ?? const [];
        final isPausedToday = HabitScheduleEngine.isPausedOnDate(pauses, today);
        final isScheduled = HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: today,
          pauseWindows: pauses,
        );
        if (!isScheduled) {
          continue;
        }
        entries.add(
          ScheduledHabitEntry(
            habit: habit,
            occurrence: todayOccurrences[habit.id],
            isScheduledOnDate: true,
            isPausedOnDate: isPausedToday,
          ),
        );
      }

      entries.sort((a, b) => a.habit.title.toLowerCase().compareTo(
            b.habit.title.toLowerCase(),
          ));
      return entries;
    });
  }

  Stream<List<ScheduledHabitEntry>> watchFilteredHabits({
    required HabitFilter filter,
    required DateTime today,
  }) {
    final isoDate = DateFormatting.toIsoDate(today);
    return _watchSnapshot().map((snapshot) {
      final categoryNames = _categoryNameMap(snapshot.categories);
      final pausesByHabit = _groupPauses(snapshot.pauses);
      final todayOccurrences = <int, HabitOccurrenceRecord>{};
      for (final row in snapshot.occurrences) {
        if (row.occurrenceDate == isoDate) {
          todayOccurrences[row.habitId] = _mapOccurrence(row);
        }
      }

      final entries = <ScheduledHabitEntry>[];
      for (final row in snapshot.habits) {
        final habit = _mapHabit(row, categoryNames);
        final matchesFilter = switch (filter) {
          HabitFilter.all => !habit.isArchived,
          HabitFilter.active => !habit.isArchived && !habit.isPaused,
          HabitFilter.paused => !habit.isArchived && habit.isPaused,
          HabitFilter.archived => habit.isArchived,
        };
        if (!matchesFilter) {
          continue;
        }

        final pauses = pausesByHabit[habit.id] ?? const [];
        final isPausedToday =
            habit.isPaused || HabitScheduleEngine.isPausedOnDate(pauses, today);
        final isScheduled = HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: today,
          pauseWindows: pauses,
        );
        entries.add(
          ScheduledHabitEntry(
            habit: habit,
            occurrence: todayOccurrences[habit.id],
            isScheduledOnDate: isScheduled,
            isPausedOnDate: isPausedToday,
          ),
        );
      }

      entries.sort((a, b) => a.habit.title.toLowerCase().compareTo(
            b.habit.title.toLowerCase(),
          ));
      return entries;
    });
  }

  Stream<HabitDetailData?> watchHabitDetail({
    required int habitId,
    required DateTime today,
  }) {
    return _watchSnapshot().map((snapshot) {
      Habit? row;
      for (final candidate in snapshot.habits) {
        if (candidate.id == habitId) {
          row = candidate;
          break;
        }
      }
      if (row == null) {
        return null;
      }

      final categoryNames = _categoryNameMap(snapshot.categories);
      final habit = _mapHabit(row, categoryNames);
      final pauses = snapshot.pauses
          .where((p) => p.habitId == habitId)
          .map(_mapPause)
          .toList();
      final records = snapshot.occurrences
          .where((o) => o.habitId == habitId)
          .map(_mapOccurrence)
          .toList();

      final byDate = <String, HabitOccurrenceRecord>{
        for (final record in records) record.occurrenceDate: record,
      };

      final stats = HabitScheduleEngine.computeStats(
        habit: habit,
        occurrences: records,
        pauseWindows: pauses,
        today: today,
      );

      final recentHistory = records.toList()
        ..sort((a, b) => b.occurrenceDate.compareTo(a.occurrenceDate));

      return HabitDetailData(
        habit: habit,
        stats: stats,
        occurrencesByDate: byDate,
        pauseWindows: pauses,
        recentHistory: recentHistory,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------------

  Future<HabitCategoryItem> createCategory({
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
      return HabitCategoryItem(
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
    return HabitCategoryItem(id: id, name: trimmed, colorHex: colorHex);
  }

  // ---------------------------------------------------------------------------
  // Habit CRUD & Lifecycle
  // ---------------------------------------------------------------------------

  void _validateDraft(HabitDraft draft) {
    final title = draft.title.trim();
    if (title.isEmpty) {
      throw ArgumentError('Habit name is required.');
    }
    if (draft.endDate != null &&
        DateFormatting.isBeforeDay(draft.endDate!, draft.startDate)) {
      throw ArgumentError('End date cannot be earlier than start date.');
    }
    if (draft.scheduleType == HabitScheduleType.custom &&
        draft.customWeekdays.isEmpty) {
      throw ArgumentError('Select at least one weekday for a custom schedule.');
    }
    if (draft.targetDurationMinutes != null &&
        draft.targetDurationMinutes! < 0) {
      throw ArgumentError('Target duration cannot be negative.');
    }
  }

  Future<int> createHabit(HabitDraft draft, {DateTime? today}) async {
    _validateDraft(draft);
    final referenceToday = DateFormatting.dateOnly(today ?? DateTime.now());
    final startIso = DateFormatting.toIsoDate(draft.startDate);
    final endIso = draft.endDate != null
        ? DateFormatting.toIsoDate(draft.endDate!)
        : null;
    final configJson = HabitScheduleConfig(
      weekdays: draft.scheduleType == HabitScheduleType.custom
          ? draft.customWeekdays
          : const {},
    ).toJsonString();

    return _database.transaction(() async {
      final now = DateTime.now();
      final habitId = await _database.into(_database.habits).insert(
        HabitsCompanion.insert(
          title: draft.title.trim(),
          description: Value(draft.description.trim()),
          categoryId: Value(draft.categoryId),
          scheduleType: Value(draft.scheduleType.storageValue),
          scheduleConfigJson: Value(configJson),
          targetDurationMinutes: Value(
            draft.targetDurationMinutes == 0 ? null : draft.targetDurationMinutes,
          ),
          startDate: startIso,
          endDate: Value(endIso),
          reminderHour: Value(draft.reminderHour),
          reminderMinute: Value(draft.reminderMinute),
          reminderEnabled: Value(draft.reminderEnabled),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
      );

      final createdHabit = HabitDefinition(
        id: habitId,
        title: draft.title.trim(),
        description: draft.description.trim(),
        categoryId: draft.categoryId,
        scheduleType: draft.scheduleType,
        customWeekdays: draft.customWeekdays,
        targetDurationMinutes: draft.targetDurationMinutes == 0
            ? null
            : draft.targetDurationMinutes,
        isPaused: false,
        isArchived: false,
        startDate: startIso,
        endDate: endIso,
        reminderHour: draft.reminderHour,
        reminderMinute: draft.reminderMinute,
        reminderEnabled: draft.reminderEnabled,
        createdAt: now,
        updatedAt: now,
      );

      if (HabitScheduleEngine.isScheduledOnDate(
        habit: createdHabit,
        date: referenceToday,
        pauseWindows: const [],
      )) {
        await _insertOccurrenceIfMissing(
          habitId: habitId,
          isoDate: DateFormatting.toIsoDate(referenceToday),
          status: HabitOccurrenceStatus.pending,
        );
      }

      return habitId;
    });
  }

  Future<void> updateHabit({
    required int habitId,
    required HabitDraft draft,
    DateTime? today,
  }) async {
    _validateDraft(draft);
    final referenceToday = DateFormatting.dateOnly(today ?? DateTime.now());
    final startIso = DateFormatting.toIsoDate(draft.startDate);
    final endIso = draft.endDate != null
        ? DateFormatting.toIsoDate(draft.endDate!)
        : null;
    final configJson = HabitScheduleConfig(
      weekdays: draft.scheduleType == HabitScheduleType.custom
          ? draft.customWeekdays
          : const {},
    ).toJsonString();

    await _database.transaction(() async {
      final existing = await (_database.select(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .getSingleOrNull();
      if (existing == null) {
        throw StateError('Habit $habitId not found.');
      }

      await (_database.update(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .write(
        HabitsCompanion(
          title: Value(draft.title.trim()),
          description: Value(draft.description.trim()),
          categoryId: Value(draft.categoryId),
          scheduleType: Value(draft.scheduleType.storageValue),
          scheduleConfigJson: Value(configJson),
          targetDurationMinutes: Value(
            draft.targetDurationMinutes == 0 ? null : draft.targetDurationMinutes,
          ),
          startDate: Value(startIso),
          endDate: Value(endIso),
          reminderHour: Value(draft.reminderHour),
          reminderMinute: Value(draft.reminderMinute),
          reminderEnabled: Value(draft.reminderEnabled),
          updatedAt: Value(DateTime.now()),
        ),
      );

      final pauses = (await (_database.select(_database.habitPauseIntervals)
                ..where((t) => t.habitId.equals(habitId)))
              .get())
          .map(_mapPause)
          .toList();

      final updatedDefinition = HabitDefinition(
        id: habitId,
        title: draft.title.trim(),
        description: draft.description.trim(),
        categoryId: draft.categoryId,
        scheduleType: draft.scheduleType,
        customWeekdays: draft.customWeekdays,
        targetDurationMinutes: draft.targetDurationMinutes == 0
            ? null
            : draft.targetDurationMinutes,
        isPaused: existing.isPaused,
        isArchived: existing.isArchived,
        startDate: startIso,
        endDate: endIso,
        reminderHour: draft.reminderHour,
        reminderMinute: draft.reminderMinute,
        reminderEnabled: draft.reminderEnabled,
        createdAt: existing.createdAt,
        updatedAt: DateTime.now(),
      );

      if (!existing.isPaused &&
          !existing.isArchived &&
          HabitScheduleEngine.isScheduledOnDate(
            habit: updatedDefinition,
            date: referenceToday,
            pauseWindows: pauses,
          )) {
        await _insertOccurrenceIfMissing(
          habitId: habitId,
          isoDate: DateFormatting.toIsoDate(referenceToday),
          status: HabitOccurrenceStatus.pending,
        );
      }
    });
  }

  Future<void> pauseHabit({
    required int habitId,
    required DateTime onDate,
  }) async {
    final pauseIso = DateFormatting.toIsoDate(onDate);
    await _database.transaction(() async {
      final existing = await (_database.select(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .getSingleOrNull();
      if (existing == null || existing.isPaused || existing.isArchived) {
        return;
      }

      await (_database.update(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .write(
        HabitsCompanion(
          isPaused: const Value(true),
          pausedAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );

      await _database.into(_database.habitPauseIntervals).insert(
        HabitPauseIntervalsCompanion.insert(
          habitId: habitId,
          startDate: pauseIso,
        ),
      );

      // Remove only unstarted 'pending' occurrences on/after the pause date;
      // completed/partial/skipped records remain intact.
      await (_database.delete(_database.habitOccurrences)
            ..where(
              (t) =>
                  t.habitId.equals(habitId) &
                  t.status.equals(HabitOccurrenceStatus.pending.storageValue) &
                  t.occurrenceDate.isBiggerOrEqualValue(pauseIso),
            ))
          .go();
    });
  }

  Future<void> resumeHabit({
    required int habitId,
    required DateTime onDate,
  }) async {
    final resumeDay = DateFormatting.dateOnly(onDate);
    final resumeIso = DateFormatting.toIsoDate(resumeDay);
    final previousIso = DateFormatting.toIsoDate(
      DateFormatting.addDays(resumeDay, -1),
    );

    await _database.transaction(() async {
      final existing = await (_database.select(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .getSingleOrNull();
      if (existing == null || !existing.isPaused) {
        return;
      }

      await (_database.update(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .write(
        HabitsCompanion(
          isPaused: const Value(false),
          pausedAt: const Value(null),
          updatedAt: Value(DateTime.now()),
        ),
      );

      final openIntervals = await (_database.select(_database.habitPauseIntervals)
            ..where((t) => t.habitId.equals(habitId) & t.endDate.isNull()))
          .get();

      for (final interval in openIntervals) {
        if (interval.startDate.compareTo(resumeIso) >= 0) {
          // Paused and resumed on the same day -> remove interval cleanly.
          await (_database.delete(_database.habitPauseIntervals)
                ..where((t) => t.id.equals(interval.id)))
              .go();
        } else {
          await (_database.update(_database.habitPauseIntervals)
                ..where((t) => t.id.equals(interval.id)))
              .write(
            HabitPauseIntervalsCompanion(endDate: Value(previousIso)),
          );
        }
      }

      final pauses = (await (_database.select(_database.habitPauseIntervals)
                ..where((t) => t.habitId.equals(habitId)))
              .get())
          .map(_mapPause)
          .toList();

      final definition = _mapHabit(
        existing.copyWith(isPaused: false),
        const {},
      );
      if (!existing.isArchived &&
          HabitScheduleEngine.isScheduledOnDate(
            habit: definition,
            date: resumeDay,
            pauseWindows: pauses,
          )) {
        await _insertOccurrenceIfMissing(
          habitId: habitId,
          isoDate: resumeIso,
          status: HabitOccurrenceStatus.pending,
        );
      }
    });
  }

  Future<void> archiveHabit({required int habitId}) async {
    await (_database.update(_database.habits)
          ..where((t) => t.id.equals(habitId)))
        .write(
      HabitsCompanion(
        isArchived: const Value(true),
        archivedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> unarchiveHabit({required int habitId}) async {
    await (_database.update(_database.habits)
          ..where((t) => t.id.equals(habitId)))
        .write(
      HabitsCompanion(
        isArchived: const Value(false),
        archivedAt: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Permanently deletes a habit AND cascades removal of its occurrence and
  /// pause history (`ON DELETE CASCADE`).
  Future<void> deleteHabit({required int habitId}) async {
    await _database.transaction(() async {
      await (_database.delete(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .go();
    });
  }

  // ---------------------------------------------------------------------------
  // Occurrences & Rollover
  // ---------------------------------------------------------------------------

  Future<void> _insertOccurrenceIfMissing({
    required int habitId,
    required String isoDate,
    required HabitOccurrenceStatus status,
  }) async {
    await _database.into(_database.habitOccurrences).insert(
          HabitOccurrencesCompanion.insert(
            habitId: habitId,
            occurrenceDate: isoDate,
            status: Value(status.storageValue),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Ensures scheduled, non-paused, non-archived habits have an occurrence row
  /// for [date]. Never duplicates existing rows and never marks [today] or
  /// future dates as `missed`.
  Future<void> ensureOccurrencesForDate({
    required DateTime date,
    required DateTime today,
  }) async {
    final targetDay = DateFormatting.dateOnly(date);
    final targetIso = DateFormatting.toIsoDate(targetDay);
    final isPastDay = DateFormatting.isBeforeDay(targetDay, today);
    final defaultStatus = isPastDay
        ? HabitOccurrenceStatus.missed
        : HabitOccurrenceStatus.pending;

    await _database.transaction(() async {
      final habitRows = await _database.select(_database.habits).get();
      final pauseRows =
          await _database.select(_database.habitPauseIntervals).get();
      final pausesByHabit = _groupPauses(pauseRows);

      for (final row in habitRows) {
        final definition = _mapHabit(row, const {});
        if (definition.isArchived || definition.isPaused) {
          continue;
        }
        final pauses = pausesByHabit[definition.id] ?? const [];
        if (HabitScheduleEngine.isScheduledOnDate(
          habit: definition,
          date: targetDay,
          pauseWindows: pauses,
        )) {
          await _insertOccurrenceIfMissing(
            habitId: definition.id,
            isoDate: targetIso,
            status: defaultStatus,
          );
        }
      }
    });
  }

  /// Marks any existing `pending` occurrences strictly before [today] as
  /// `missed`. Never touches [today] or future dates, and skips paused dates.
  Future<int> markOverduePendingAsMissed({required DateTime today}) async {
    final todayIso = DateFormatting.toIsoDate(today);
    return _database.transaction(() async {
      final pendingRows = await (_database.select(_database.habitOccurrences)
            ..where(
              (t) =>
                  t.status.equals(HabitOccurrenceStatus.pending.storageValue) &
                  t.occurrenceDate.isSmallerThanValue(todayIso),
            ))
          .get();

      if (pendingRows.isEmpty) {
        return 0;
      }

      final pauseRows =
          await _database.select(_database.habitPauseIntervals).get();
      final pausesByHabit = _groupPauses(pauseRows);

      var updatedCount = 0;
      for (final row in pendingRows) {
        final pauses = pausesByHabit[row.habitId] ?? const [];
        final isPaused = pauses.any((w) => w.containsDate(row.occurrenceDate));
        if (isPaused) {
          continue;
        }
        await (_database.update(_database.habitOccurrences)
              ..where((t) => t.id.equals(row.id)))
            .write(
          HabitOccurrencesCompanion(
            status: Value(HabitOccurrenceStatus.missed.storageValue),
            recordedAt: Value(DateTime.now()),
          ),
        );
        updatedCount++;
      }
      return updatedCount;
    });
  }

  /// Records or updates the occurrence status for a single `(habitId, date)`.
  Future<void> recordOccurrenceStatus({
    required int habitId,
    required DateTime date,
    required HabitOccurrenceStatus status,
    int? actualDurationMinutes,
    String notes = '',
  }) async {
    final isoDate = DateFormatting.toIsoDate(date);
    if (status == HabitOccurrenceStatus.partial &&
        actualDurationMinutes != null &&
        actualDurationMinutes < 0) {
      throw ArgumentError('Actual minutes cannot be negative.');
    }

    await _database.transaction(() async {
      final habitRow = await (_database.select(_database.habits)
            ..where((t) => t.id.equals(habitId)))
          .getSingleOrNull();
      if (habitRow == null) {
        throw StateError('Habit $habitId not found.');
      }

      final resolvedActualMinutes = switch (status) {
        HabitOccurrenceStatus.completed =>
          actualDurationMinutes ?? habitRow.targetDurationMinutes,
        HabitOccurrenceStatus.partial => actualDurationMinutes ?? 0,
        HabitOccurrenceStatus.pending ||
        HabitOccurrenceStatus.skipped ||
        HabitOccurrenceStatus.missed =>
          actualDurationMinutes,
      };

      final ratio = HabitScheduleEngine.calculateCompletionRatio(
        status: status,
        actualMinutes: resolvedActualMinutes,
        targetMinutes: habitRow.targetDurationMinutes,
      );

      final now = DateTime.now();
      final existing = await (_database.select(_database.habitOccurrences)
            ..where(
              (t) =>
                  t.habitId.equals(habitId) &
                  t.occurrenceDate.equals(isoDate),
            ))
          .getSingleOrNull();

      final companion = HabitOccurrencesCompanion(
        habitId: Value(habitId),
        occurrenceDate: Value(isoDate),
        status: Value(status.storageValue),
        actualDurationMinutes: Value(resolvedActualMinutes),
        completionRatio: Value(ratio),
        notes: Value(notes.trim()),
        completedAt: Value(
          status == HabitOccurrenceStatus.completed ? now : null,
        ),
        recordedAt: Value(now),
      );

      if (existing == null) {
        await _database.into(_database.habitOccurrences).insert(companion);
      } else {
        await (_database.update(_database.habitOccurrences)
              ..where((t) => t.id.equals(existing.id)))
            .write(companion);
      }
    });
  }
}

class _HabitSnapshot {
  const _HabitSnapshot({
    required this.habits,
    required this.categories,
    required this.occurrences,
    required this.pauses,
  });

  final List<Habit> habits;
  final List<Category> categories;
  final List<HabitOccurrence> occurrences;
  final List<HabitPauseInterval> pauses;
}
