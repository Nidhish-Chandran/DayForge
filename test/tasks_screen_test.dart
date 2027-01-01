import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/task_models.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/repositories/task_repository.dart';
import 'package:dayforge/screens/tasks_screen.dart';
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
      'TasksScreen empty states render cleanly in ${mode.name} theme',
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
              home: const TasksScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tasks'), findsOneWidget);
        expect(find.text('Add task'), findsOneWidget);
        expect(find.text('No tasks yet'), findsOneWidget);
        expect(find.text('Create first task'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await disposeDb(tester, db);
      },
    );
  }

  testWidgets(
    'TasksScreen displays overdue/today/upcoming, sorting, and 1-tap complete',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = TaskRepository(db);

      await repo.createTask(
        TaskDraft(
          title: 'Overdue Invoice',
          scheduledDate: DateTime(2026, 12, 21),
          priority: TaskPriority.high,
        ),
      );
      await repo.createTask(
        TaskDraft(
          title: 'Prepare Slides',
          scheduledDate: today,
          priority: TaskPriority.urgent,
          estimatedDurationMinutes: 60,
        ),
      );
      await repo.createTask(
        TaskDraft(
          title: 'Dentist Visit',
          scheduledDate: DateTime(2026, 12, 25),
          priority: TaskPriority.low,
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
            home: const TasksScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Overdue (1)'), findsOneWidget);
      expect(find.text('Overdue Invoice'), findsOneWidget);
      expect(find.text("Today's tasks (1)"), findsOneWidget);
      expect(find.text('Prepare Slides'), findsOneWidget);
      expect(find.text('Urgent'), findsOneWidget);
      expect(find.text('1h est.'), findsOneWidget);
      expect(find.text('• 1h est.'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Upcoming (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Dentist Visit'), findsOneWidget);

      // 1-tap complete Prepare Slides -> moves to Completed.
      await tester.scrollUntilVisible(
        find.bySemanticsLabel('Complete Prepare Slides'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.bySemanticsLabel('Complete Prepare Slides'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Completed (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Completed (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await disposeDb(tester, db);
    },
  );
}
