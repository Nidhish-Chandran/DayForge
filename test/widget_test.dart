import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/app.dart';
import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/providers/security_provider.dart';
import 'package:dayforge/services/secure_storage_service.dart';

void main() {
  testWidgets(
    'renders five-tab navigation shell, dashboard, and honest settings',
    (WidgetTester tester) async {
      final testDb = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(testDb),
            currentDateProvider.overrideWithValue(DateTime(2026, 12, 22)),
            secureStorageServiceProvider.overrideWithValue(
              InMemorySecureKeyValueStore(),
            ),
          ],
          child: const DayForgeApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Home dashboard renders with zero fake sample records.
      expect(find.text('DayForge'), findsOneWidget);
      expect(find.text('Tuesday, December 22'), findsOneWidget);
      expect(find.text('No active habits yet'), findsOneWidget);
      expect(find.text('No tasks scheduled today'), findsOneWidget);

      // Five bottom navigation destinations exist.
      for (final label in ['Home', 'Habits', 'Tasks', 'Insights', 'Settings']) {
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }

      // Navigate across all remaining tabs.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Habits'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Today's scheduled habits"), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Tasks'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add task'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Insights'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your Insights'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();

      // Switching theme mode updates MaterialApp themeMode.
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.themeMode, ThemeMode.light);

      // Scroll down past Notifications & Security controls to verify status.
      await tester.scrollUntilVisible(
        find.text('Security & privacy status'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.scrollUntilVisible(
        find.text('Database encryption'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Database encryption'), findsOneWidget);
      expect(
        find.textContaining('SQLCipher'),
        findsWidgets,
      );

      // Unmount ProviderScope and flush real async Drift stream teardown.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(testDb.close);
    },
  );
}
