import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/habit_models.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/screens/habits_screen.dart';
import 'package:dayforge/theme/app_theme.dart';

void main() {
  final today = DateTime(2026, 12, 23);

  Future<void> disposeDb(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(db.close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets(
      'HabitsScreen empty states render cleanly in ${mode.name} theme',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              currentDateProvider.overrideWithValue(today),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: mode,
              home: const HabitsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Habits'), findsOneWidget);
        expect(find.text('Add habit'), findsOneWidget);
        expect(find.text("Today's progress"), findsOneWidget);
        expect(find.text('No habits scheduled today'), findsOneWidget);
        expect(find.text('Create first habit'), findsOneWidget);
        expect(find.text('0%'), findsNothing);
        expect(tester.takeException(), isNull);

        await disposeDb(tester, db);
      },
    );
  }

  testWidgets(
    'HabitsScreen displays completed, partial, skipped, pending, filters, and '
    'opens completion sheet to update status',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = HabitRepository(db);

      final cat = await repo.createCategory(name: 'Health');
      final walkId = await repo.createHabit(
        HabitDraft(
          title: 'Morning Walk',
          categoryId: cat.id,
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 30,
          startDate: today,
        ),
        today: today,
      );
      final readId = await repo.createHabit(
        HabitDraft(
          title: 'Deep Reading',
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 40,
          startDate: today,
        ),
        today: today,
      );
      final stretchId = await repo.createHabit(
        HabitDraft(
          title: 'Evening Stretch',
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 15,
          startDate: today,
        ),
        today: today,
      );
      final journalId = await repo.createHabit(
        HabitDraft(
          title: 'Daily Journal',
          scheduleType: HabitScheduleType.daily,
          startDate: today,
        ),
        today: today,
      );
      final pausedId = await repo.createHabit(
        HabitDraft(
          title: 'Piano Practice',
          scheduleType: HabitScheduleType.daily,
          startDate: today,
        ),
        today: today,
      );
      await repo.pauseHabit(habitId: pausedId, onDate: today);
      final archivedId = await repo.createHabit(
        HabitDraft(
          title: 'Old Routine',
          scheduleType: HabitScheduleType.daily,
          startDate: today,
        ),
        today: today,
      );
      await repo.archiveHabit(habitId: archivedId);

      await repo.recordOccurrenceStatus(
        habitId: walkId,
        date: today,
        status: HabitOccurrenceStatus.completed,
        actualDurationMinutes: 30,
      );
      await repo.recordOccurrenceStatus(
        habitId: readId,
        date: today,
        status: HabitOccurrenceStatus.partial,
        actualDurationMinutes: 15,
      );
      await repo.recordOccurrenceStatus(
        habitId: stretchId,
        date: today,
        status: HabitOccurrenceStatus.skipped,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            currentDateProvider.overrideWithValue(today),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const HabitsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1 of 4 scheduled active habits completed, 1 partial, 1 paused.
      expect(find.text('1/4'), findsOneWidget);
      expect(find.textContaining('1 partial'), findsOneWidget);
      expect(find.textContaining('1 paused'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Partial'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('Health'), findsWidgets);

      // Update Daily Journal via completion sheet -> 2/4 completed.
      final journalToggle = find.bySemanticsLabel(
        'Update status for Daily Journal (Pending)',
      );
      await tester.ensureVisible(journalToggle);
      await tester.pumpAndSettle();
      await tester.tap(journalToggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save status'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text("Today's progress"),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('2/4'), findsOneWidget);

      // Check Paused & Archived filters.
      await tester.scrollUntilVisible(
        find.text('Paused'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Paused'));
      await tester.pumpAndSettle();
      expect(find.text('Piano Practice'), findsOneWidget);

      await tester.tap(find.text('Archived'));
      await tester.pumpAndSettle();
      expect(find.text('Old Routine'), findsOneWidget);

      // Sanity check unused id lint avoidance.
      expect(journalId, isPositive);
      expect(tester.takeException(), isNull);

      await disposeDb(tester, db);
    },
  );
}
