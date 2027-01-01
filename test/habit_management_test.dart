import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/dashboard_summary.dart';
import 'package:dayforge/models/habit_analytics.dart';
import 'package:dayforge/models/habit_models.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/screens/habits_screen.dart';

void main() {
  late AppDatabase database;
  late HabitRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = HabitRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('1. creates a habit with category, duration, and reminder', () async {
    final today = DateTime(2026, 12, 22);
    final category = await repository.createCategory(name: 'Health');

    final habitId = await repository.createHabit(
      HabitDraft(
        title: 'Morning Run',
        description: 'Easy 5km pace',
        categoryId: category.id,
        scheduleType: HabitScheduleType.daily,
        targetDurationMinutes: 45,
        startDate: today,
        reminderHour: 6,
        reminderMinute: 30,
      ),
      today: today,
    );

    final detail = await repository
        .watchHabitDetail(habitId: habitId, today: today)
        .first;
    expect(detail, isNotNull);
    expect(detail!.habit.title, 'Morning Run');
    expect(detail.habit.description, 'Easy 5km pace');
    expect(detail.habit.categoryName, 'Health');
    expect(detail.habit.targetDurationMinutes, 45);
    expect(detail.habit.reminderHour, 6);
    expect(detail.habit.reminderMinute, 30);
    expect(detail.occurrencesByDate.containsKey('2026-12-22'), isTrue);
    expect(
      detail.occurrencesByDate['2026-12-22']!.status,
      HabitOccurrenceStatus.pending,
    );
  });

  test('2. edits an existing habit without duplicating definitions', () async {
    final today = DateTime(2026, 12, 22);
    final habitId = await repository.createHabit(
      HabitDraft(
        title: 'Read',
        scheduleType: HabitScheduleType.daily,
        targetDurationMinutes: 20,
        startDate: today,
      ),
      today: today,
    );

    await repository.updateHabit(
      habitId: habitId,
      draft: HabitDraft(
        title: 'Deep Reading',
        description: 'Non-fiction only',
        scheduleType: HabitScheduleType.weekdays,
        targetDurationMinutes: 60,
        startDate: today,
      ),
      today: today,
    );

    final allHabits = await database.select(database.habits).get();
    expect(allHabits.length, 1);
    expect(allHabits.first.title, 'Deep Reading');
    expect(allHabits.first.scheduleType, 'weekdays');
    expect(allHabits.first.targetDurationMinutes, 60);
  });

  test(
    '3. deleting a habit cascades history while archiving preserves it',
    () async {
      final today = DateTime(2026, 12, 22);
      final archivedId = await repository.createHabit(
        HabitDraft(
          title: 'Journal',
          scheduleType: HabitScheduleType.daily,
          startDate: DateTime(2026, 12, 20),
        ),
        today: today,
      );
      await repository.recordOccurrenceStatus(
        habitId: archivedId,
        date: today,
        status: HabitOccurrenceStatus.completed,
      );
      await repository.archiveHabit(habitId: archivedId);

      final archivedDetail = await repository
          .watchHabitDetail(habitId: archivedId, today: today)
          .first;
      expect(archivedDetail!.habit.isArchived, isTrue);
      expect(archivedDetail.stats.totalCompletedDays, 1);

      final deletedId = await repository.createHabit(
        HabitDraft(
          title: 'Temporary Habit',
          scheduleType: HabitScheduleType.daily,
          startDate: today,
        ),
        today: today,
      );
      await repository.recordOccurrenceStatus(
        habitId: deletedId,
        date: today,
        status: HabitOccurrenceStatus.completed,
      );
      await repository.pauseHabit(habitId: deletedId, onDate: today);
      await repository.deleteHabit(habitId: deletedId);

      final deletedRow = await (database.select(database.habits)
            ..where((t) => t.id.equals(deletedId)))
          .getSingleOrNull();
      final deletedOccurrences = await (database.select(
        database.habitOccurrences,
      )..where((t) => t.habitId.equals(deletedId))).get();
      final deletedPauses = await (database.select(
        database.habitPauseIntervals,
      )..where((t) => t.habitId.equals(deletedId))).get();

      expect(deletedRow, isNull);
      expect(deletedOccurrences, isEmpty);
      expect(deletedPauses, isEmpty);
    },
  );

  test('4. daily scheduling matches every day in active period', () {
    final habit = _buildHabit(
      scheduleType: HabitScheduleType.daily,
      startDate: '2026-12-21',
    );

    for (var offset = 0; offset < 7; offset++) {
      final date = DateFormatting.addDays(DateTime(2026, 12, 21), offset);
      expect(
        HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: date,
          pauseWindows: const [],
        ),
        isTrue,
      );
    }
  });

  test('5. weekday scheduling matches Mon–Fri only', () {
    final habit = _buildHabit(
      scheduleType: HabitScheduleType.weekdays,
      startDate: '2026-12-21', // Monday
    );

    // Mon 21..Fri 25 true, Sat 26..Sun 27 false.
    for (var i = 0; i < 5; i++) {
      expect(
        HabitScheduleEngine.matchesFrequency(
          habit,
          DateTime(2026, 12, 21 + i),
        ),
        isTrue,
      );
    }
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 26)), isFalse);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 27)), isFalse);
  });

  test('6. weekend scheduling matches Sat–Sun only', () {
    final habit = _buildHabit(
      scheduleType: HabitScheduleType.weekends,
      startDate: '2026-12-21',
    );

    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 25)), isFalse);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 26)), isTrue);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 27)), isTrue);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 28)), isFalse);
  });

  test('7. custom weekday scheduling matches selected days only', () {
    final habit = _buildHabit(
      scheduleType: HabitScheduleType.custom,
      customWeekdays: const {DateTime.monday, DateTime.wednesday, DateTime.friday},
      startDate: '2026-12-21',
    );

    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 21)), isTrue);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 22)), isFalse);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 23)), isTrue);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 24)), isFalse);
    expect(HabitScheduleEngine.matchesFrequency(habit, DateTime(2026, 12, 25)), isTrue);
  });

  test('8. prevents duplicate occurrences across repeated sync calls', () async {
    final today = DateTime(2026, 12, 22);
    final habitId = await repository.createHabit(
      HabitDraft(
        title: 'Hydrate',
        scheduleType: HabitScheduleType.daily,
        startDate: today,
      ),
      today: today,
    );

    await repository.ensureOccurrencesForDate(date: today, today: today);
    await repository.ensureOccurrencesForDate(date: today, today: today);

    final rows = await (database.select(
      database.habitOccurrences,
    )..where((t) => t.habitId.equals(habitId))).get();
    expect(rows.length, 1);

    // Direct duplicate insert also fails at SQLite constraint level.
    expect(
      () => database.into(database.habitOccurrences).insert(
        HabitOccurrencesCompanion.insert(
          habitId: habitId,
          occurrenceDate: '2026-12-22',
        ),
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('9. records completed status with completion timestamp', () async {
    final today = DateTime(2026, 12, 22);
    final habitId = await repository.createHabit(
      HabitDraft(
        title: 'Meditate',
        scheduleType: HabitScheduleType.daily,
        targetDurationMinutes: 20,
        startDate: today,
      ),
      today: today,
    );

    await repository.recordOccurrenceStatus(
      habitId: habitId,
      date: today,
      status: HabitOccurrenceStatus.completed,
      notes: 'Focused session',
    );

    final record = await (database.select(database.habitOccurrences)
          ..where((t) => t.habitId.equals(habitId)))
        .getSingle();
    expect(record.status, 'completed');
    expect(record.actualDurationMinutes, 20);
    expect(record.completionRatio, 1.0);
    expect(record.completedAt, isNotNull);
    expect(record.notes, 'Focused session');
  });

  test(
    '10. partial completion logs actual minutes and is never treated as full',
    () async {
      final today = DateTime(2026, 12, 22);
      final habitId = await repository.createHabit(
        HabitDraft(
          title: 'Study Dart',
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 60,
          startDate: today,
        ),
        today: today,
      );

      await repository.recordOccurrenceStatus(
        habitId: habitId,
        date: today,
        status: HabitOccurrenceStatus.partial,
        actualDurationMinutes: 25,
      );

      final detail = await repository
          .watchHabitDetail(habitId: habitId, today: today)
          .first;
      final occ = detail!.occurrencesByDate['2026-12-22']!;
      expect(occ.status, HabitOccurrenceStatus.partial);
      expect(occ.actualDurationMinutes, 25);
      expect(occ.completionRatio, closeTo(25 / 60, 0.001));
      expect(occ.completedAt, isNull);
      expect(detail.stats.totalCompletedDays, 0);
      expect(detail.stats.totalPartialDays, 1);
      expect(detail.stats.totalActualMinutes, 25);
      expect(detail.stats.currentStreak, 0);
    },
  );

  test(
    '11. pause stops occurrence generation and resume does not backfill',
    () async {
      final dec18 = DateTime(2026, 12, 18);
      final dec19 = DateTime(2026, 12, 19);
      final dec20 = DateTime(2026, 12, 20);
      final dec21 = DateTime(2026, 12, 21);
      final dec22 = DateTime(2026, 12, 22);

      final habitId = await repository.createHabit(
        HabitDraft(
          title: 'Stretch',
          scheduleType: HabitScheduleType.daily,
          startDate: dec18,
        ),
        today: dec18,
      );
      await repository.recordOccurrenceStatus(
        habitId: habitId,
        date: dec18,
        status: HabitOccurrenceStatus.completed,
      );

      // Pause on Dec 19.
      await repository.pauseHabit(habitId: habitId, onDate: dec19);
      await repository.ensureOccurrencesForDate(date: dec20, today: dec20);
      await repository.ensureOccurrencesForDate(date: dec21, today: dec21);

      final whilePaused = await (database.select(
        database.habitOccurrences,
      )..where((t) => t.habitId.equals(habitId))).get();
      expect(whilePaused.map((r) => r.occurrenceDate).toList(), ['2026-12-18']);

      // Resume on Dec 22; paused days (19, 20, 21) must NOT be backfilled or
      // marked missed, and streak stays alive from Dec 18!
      await repository.resumeHabit(habitId: habitId, onDate: dec22);
      await repository.markOverduePendingAsMissed(today: dec22);

      final detail = await repository
          .watchHabitDetail(habitId: habitId, today: dec22)
          .first;
      expect(detail!.occurrencesByDate.containsKey('2026-12-19'), isFalse);
      expect(detail.occurrencesByDate.containsKey('2026-12-20'), isFalse);
      expect(detail.occurrencesByDate.containsKey('2026-12-21'), isFalse);
      expect(detail.occurrencesByDate.containsKey('2026-12-22'), isTrue);
      expect(detail.stats.totalMissedDays, 0);
      expect(detail.stats.currentStreak, 1);
    },
  );

  test(
    '12. streak calculation uses scheduled occurrences with clear status rules',
    () {
      // Custom Mon/Wed/Fri starting Mon Dec 14, evaluated on Mon Dec 28.
      final habit = _buildHabit(
        scheduleType: HabitScheduleType.custom,
        customWeekdays: const {
          DateTime.monday,
          DateTime.wednesday,
          DateTime.friday,
        },
        startDate: '2026-12-14',
      );
      final occurrences = [
        _occ('2026-12-14', HabitOccurrenceStatus.completed, 30), // streak 1
        _occ('2026-12-16', HabitOccurrenceStatus.skipped, 0), // preserved: 1
        _occ('2026-12-18', HabitOccurrenceStatus.completed, 30), // streak 2 (best 2)
        _occ('2026-12-21', HabitOccurrenceStatus.partial, 15), // breaks past day -> 0
        _occ('2026-12-23', HabitOccurrenceStatus.completed, 30), // streak 1
        _occ('2026-12-25', HabitOccurrenceStatus.completed, 30), // streak 2
        // 2026-12-28 (today) is pending -> does NOT break streak!
      ];

      final stats = HabitScheduleEngine.computeStats(
        habit: habit,
        occurrences: occurrences,
        pauseWindows: const [],
        today: DateTime(2026, 12, 28),
      );

      expect(stats.currentStreak, 2);
      expect(stats.bestStreak, 2);
      expect(stats.totalCompletedDays, 4);
      expect(stats.totalSkippedDays, 1);
      expect(stats.totalPartialDays, 1);
      expect(stats.totalMissedDays, 0);
      expect(stats.totalActualMinutes, 135);
    },
  );

  test(
    '13. historical rollover marks only strictly past pending rows missed',
    () async {
      final yesterday = DateTime(2026, 12, 21);
      final today = DateTime(2026, 12, 22);

      final habitId = await repository.createHabit(
        HabitDraft(
          title: 'Practice Piano',
          scheduleType: HabitScheduleType.daily,
          startDate: yesterday,
        ),
        today: yesterday,
      );
      await repository.ensureOccurrencesForDate(date: today, today: today);

      final updated = await repository.markOverduePendingAsMissed(today: today);
      expect(updated, 1);

      final detail = await repository
          .watchHabitDetail(habitId: habitId, today: today)
          .first;
      expect(
        detail!.occurrencesByDate['2026-12-21']!.status,
        HabitOccurrenceStatus.missed,
      );
      expect(
        detail.occurrencesByDate['2026-12-22']!.status,
        HabitOccurrenceStatus.pending,
      );
    },
  );

  test(
    '14. respects start/end date boundaries and local calendar rollover',
    () async {
      final habit = _buildHabit(
        scheduleType: HabitScheduleType.daily,
        startDate: '2026-12-30',
        endDate: '2027-01-02',
      );

      expect(
        HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: DateTime(2026, 12, 29),
          pauseWindows: const [],
        ),
        isFalse,
      );
      expect(
        HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: DateTime(2026, 12, 31),
          pauseWindows: const [],
        ),
        isTrue,
      );
      expect(
        HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: DateTime(2027, 1, 1),
          pauseWindows: const [],
        ),
        isTrue,
      );
      expect(
        HabitScheduleEngine.isScheduledOnDate(
          habit: habit,
          date: DateTime(2027, 1, 3),
          pauseWindows: const [],
        ),
        isFalse,
      );

      // Local arithmetic crosses leap-day boundaries accurately.
      expect(
        DateFormatting.toIsoDate(DateFormatting.addDays(DateTime(2024, 2, 28), 1)),
        '2024-02-29',
      );
      expect(
        DateFormatting.toIsoDate(DateFormatting.addDays(DateTime(2026, 12, 31), 1)),
        '2027-01-01',
      );
    },
  );

  testWidgets('Habits screen shows Add button, filters, and empty states', (
    tester,
  ) async {
    final testDb = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(testDb),
          currentDateProvider.overrideWithValue(DateTime(2026, 12, 22)),
        ],
        child: const MaterialApp(home: HabitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add habit'), findsOneWidget);
    expect(find.text('No habits scheduled today'), findsOneWidget);
    for (final filter in ['All', 'Active', 'Paused', 'Archived']) {
      expect(find.text(filter), findsOneWidget);
    }

    await tester.ensureVisible(find.text('Paused'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paused'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('No paused habits'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No paused habits'), findsOneWidget);

    await tester.ensureVisible(find.text('Archived'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('No archived habits'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No archived habits'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(testDb.close);
  });
}

HabitDefinition _buildHabit({
  required HabitScheduleType scheduleType,
  Set<int> customWeekdays = const {},
  required String startDate,
  String? endDate,
}) {
  final now = DateTime(2026, 12, 22);
  return HabitDefinition(
    id: 1,
    title: 'Test Habit',
    description: '',
    scheduleType: scheduleType,
    customWeekdays: customWeekdays,
    targetDurationMinutes: 30,
    isPaused: false,
    isArchived: false,
    startDate: startDate,
    endDate: endDate,
    createdAt: now,
    updatedAt: now,
  );
}

HabitOccurrenceRecord _occ(
  String date,
  HabitOccurrenceStatus status,
  int actualMinutes,
) {
  return HabitOccurrenceRecord(
    habitId: 1,
    occurrenceDate: date,
    status: status,
    actualDurationMinutes: actualMinutes,
  );
}
