import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/app.dart';
import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/providers/security_provider.dart';
import 'package:dayforge/services/biometric_service.dart';
import 'package:dayforge/services/pin_service.dart';
import 'package:dayforge/services/secure_storage_service.dart';

/// Secure store wrapper that holds `read()` until [gate] completes, simulating
/// slow Android Keystore reads on cold start.
class _DelayedSecureStore implements SecureKeyValueStore {
  _DelayedSecureStore(this._inner, this._gate);

  final InMemorySecureKeyValueStore _inner;
  final Completer<void> _gate;

  @override
  Future<String?> read({required String key}) async {
    await _gate.future;
    return _inner.read(key: key);
  }

  @override
  Future<void> write({required String key, required String value}) =>
      _inner.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _inner.delete(key: key);
}

class _ThrowingBiometrics implements BiometricAuthenticator {
  @override
  Future<BiometricAvailability> checkAvailability() async {
    throw StateError('Simulated biometric plugin failure');
  }

  @override
  Future<bool> authenticate({required String localizedReason}) async => false;
}

class _UnavailableBiometrics implements BiometricAuthenticator {
  @override
  Future<BiometricAvailability> checkAvailability() async =>
      const BiometricAvailability(
        isDeviceSupported: false,
        canCheckBiometrics: false,
        enrolledBiometrics: [],
      );

  @override
  Future<bool> authenticate({required String localizedReason}) async => false;
}

void main() {
  Future<void> disposeApp(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.runAsync(db.close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets(
    'locked cold start never flashes Home, Habits, Tasks, Insights, or Settings '
    'before LockScreen',
    (tester) async {
      final rawStore = InMemorySecureKeyValueStore();
      await tester.runAsync(
        () => PinService(
          rawStore,
          memoryKiB: 1024,
          iterations: 1,
          parallelism: 1,
        ).setPin('2468'),
      );

      final gate = Completer<void>();
      final delayedStore = _DelayedSecureStore(rawStore, gate);
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            currentDateProvider.overrideWithValue(DateTime(2026, 12, 23)),
            secureStorageServiceProvider.overrideWithValue(delayedStore),
            pinServiceProvider.overrideWithValue(
              PinService(
                delayedStore,
                memoryKiB: 1024,
                iterations: 1,
                parallelism: 1,
              ),
            ),
            biometricServiceProvider.overrideWithValue(_UnavailableBiometrics()),
          ],
          child: const DayForgeApp(),
        ),
      );

      // Frame 1 & subsequent frames while Keystore read is still pending:
      // Must show neutral bootstrap indicator, NEVER protected tabs or content.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      for (final tab in ['Home', 'Habits', 'Tasks', 'Insights', 'Settings']) {
        expect(find.text(tab), findsNothing);
      }
      expect(find.text('Today at a glance'), findsNothing);

      // Resolve secure storage read -> goes directly to LockScreen.
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('DayForge Locked'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Today at a glance'), findsNothing);

      // Unlock with valid PIN -> Home mounts normally.
      await tester.enterText(find.byType(TextField), '2468');
      await tester.tap(find.text('Unlock'));
      for (var i = 0; i < 10; i++) {
        if (find.text('Today at a glance').evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('DayForge Locked'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Today at a glance'), findsOneWidget);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'unlocked cold start waits for security bootstrap then opens Home cleanly',
    (tester) async {
      final rawStore = InMemorySecureKeyValueStore();
      final gate = Completer<void>();
      final delayedStore = _DelayedSecureStore(rawStore, gate);
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            currentDateProvider.overrideWithValue(DateTime(2026, 12, 23)),
            secureStorageServiceProvider.overrideWithValue(delayedStore),
            pinServiceProvider.overrideWithValue(
              PinService(
                delayedStore,
                memoryKiB: 1024,
                iterations: 1,
                parallelism: 1,
              ),
            ),
            biometricServiceProvider.overrideWithValue(_UnavailableBiometrics()),
          ],
          child: const DayForgeApp(),
        ),
      );

      // Fail-closed while initializing.
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('DayForge Locked'), findsNothing);

      // Finish loading with PIN disabled -> mounts Home directly without LockScreen.
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('DayForge Locked'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Today at a glance'), findsOneWidget);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'biometric plugin failure during locked startup fails closed to LockScreen '
    'with fallback notice',
    (tester) async {
      final store = InMemorySecureKeyValueStore();
      await tester.runAsync(
        () => PinService(
          store,
          memoryKiB: 1024,
          iterations: 1,
          parallelism: 1,
        ).setPin('2468'),
      );
      await store.write(key: 'dayforge_biometrics_enabled', value: 'true');

      final db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            currentDateProvider.overrideWithValue(DateTime(2026, 12, 23)),
            secureStorageServiceProvider.overrideWithValue(store),
            pinServiceProvider.overrideWithValue(
              PinService(
                store,
                memoryKiB: 1024,
                iterations: 1,
                parallelism: 1,
              ),
            ),
            biometricServiceProvider.overrideWithValue(_ThrowingBiometrics()),
          ],
          child: const DayForgeApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DayForge Locked'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.text(
          'Biometric check failed during startup. Enter your PIN to unlock.',
        ),
        findsOneWidget,
      );

      await disposeApp(tester, db);
    },
  );
}
