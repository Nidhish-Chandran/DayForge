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
import 'package:dayforge/theme/app_theme.dart';

void main() {
  final today = DateTime(2026, 12, 23);

  Future<void> disposeHome(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(db.close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets(
      'HomeScreen empty states render cleanly in ${mode.name} theme',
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
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('DayForge'), findsOneWidget);
        expect(find.text('Wednesday, December 23'), findsOneWidget);
        expect(find.text('Today at a glance'), findsOneWidget);
        expect(find.text('No active habits yet'), findsOneWidget);
        expect(find.text('No tasks scheduled today'), findsOneWidget);
        expect(find.text('Start your first habit'), findsOneWidget);
        expect(find.text('Start your first task'), findsOneWidget);
        expect(find.text('Add habit'), findsOneWidget);
        expect(find.text('Add task'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Focus Timer'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Focus Timer'), findsOneWidget);
        expect(find.text('My Diary'), findsOneWidget);
        expect(find.text('Goals'), findsOneWidget);
        expect(find.text('Coming soon'), findsOneWidget);
        // No misleading 0% when nothing is scheduled.
        expect(find.text('0%'), findsNothing);
        expect(tester.takeException(), isNull);

        await disposeHome(tester, db);
      },
    );
  }

  testWidgets(
    'HomeScreen populated state shows separate progress, selective priority, '
    'and supports 1-tap habit/task completion',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final habitRepo = HabitRepository(db);
      final taskRepo = TaskRepository(db);

      await habitRepo.createHabit(
        HabitDraft(
          title: 'Morning Walk',
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 30,
          startDate: today,
        ),
        today: today,
      );
      await habitRepo.createHabit(
        HabitDraft(
          title: 'Read Book',
          scheduleType: HabitScheduleType.daily,
          targetDurationMinutes: 20,
          startDate: today,
        ),
        today: today,
      );

      await taskRepo.createTask(
        TaskDraft(
          title: 'Submit Report',
          scheduledDate: today,
          priority: TaskPriority.urgent,
          estimatedDurationMinutes: 45,
        ),
      );
      await taskRepo.createTask(
        TaskDraft(
          title: 'Water Plants',
          scheduledDate: today,
          priority: TaskPriority.low,
        ),
      );
      await taskRepo.createTask(
        TaskDraft(
          title: 'Pay Bill',
          scheduledDate: DateTime(2026, 12, 21),
          priority: TaskPriority.medium,
        ),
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
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Habits & Tasks shown separately.
      expect(find.text('0/2'), findsNWidgets(2));
      expect(find.text('1 overdue'), findsOneWidget);
      expect(find.textContaining('45m est.'), findsOneWidget);
      expect(find.text('Morning Walk'), findsOneWidget);
      expect(find.text('Read Book'), findsOneWidget);
      // Scroll to make tasks visible inside the default 600px test viewport.
      await tester.scrollUntilVisible(
        find.text('Pay Bill'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Submit Report'), findsOneWidget);
      expect(find.text('Water Plants'), findsOneWidget);
      expect(find.text('Pay Bill'), findsOneWidget);

      // Selective priority badges: Urgent shown, Low/Medium suppressed.
      expect(find.text('Urgent'), findsOneWidget);
      expect(find.text('Low'), findsNothing);
      expect(find.text('Medium'), findsNothing);

      // Scroll back up to top and 1-tap complete Morning Walk -> 1/2.
      await tester.scrollUntilVisible(
        find.text('Morning Walk'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.bySemanticsLabel('Complete Morning Walk'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Today at a glance'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1/2'), findsOneWidget);

      // Scroll to Water Plants and 1-tap complete -> both progress rows 1/2.
      final waterToggle = find.bySemanticsLabel('Complete Water Plants');
      await tester.scrollUntilVisible(
        waterToggle,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(waterToggle);
      await tester.pumpAndSettle();
      await tester.tap(waterToggle);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Today at a glance'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1/2'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await disposeHome(tester, db);
    },
  );
}
