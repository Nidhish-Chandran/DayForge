import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/app.dart';
import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/providers/security_provider.dart';
import 'package:dayforge/services/biometric_service.dart';
import 'package:dayforge/services/pin_service.dart';
import 'package:dayforge/services/secure_storage_service.dart';

class _MockBiometrics implements BiometricAuthenticator {
  _MockBiometrics({this.available = false, this.authResult = false});

  bool available;
  bool authResult;

  @override
  Future<BiometricAvailability> checkAvailability() async =>
      BiometricAvailability(
        isDeviceSupported: available,
        canCheckBiometrics: available,
        enrolledBiometrics:
            available ? const [BiometricType.fingerprint] : const [],
      );

  @override
  Future<bool> authenticate({required String localizedReason}) async =>
      authResult;
}

void main() {
  Future<AppDatabase> pumpApp(
    WidgetTester tester, {
    required InMemorySecureKeyValueStore store,
    _MockBiometrics? biometrics,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentDateProvider.overrideWithValue(DateTime(2026, 12, 23)),
          secureStorageServiceProvider.overrideWithValue(store),
          pinServiceProvider.overrideWithValue(
            PinService(store, memoryKiB: 1024, iterations: 1, parallelism: 1),
          ),
          biometricServiceProvider.overrideWithValue(
            biometrics ?? _MockBiometrics(),
          ),
        ],
        child: const DayForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('App Lock & Biometrics'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
  }

  Future<void> waitForAsync(
    WidgetTester tester, {
    Finder? untilVisible,
  }) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      if (untilVisible != null && untilVisible.evaluate().isNotEmpty) {
        return;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> enablePin(WidgetTester tester, String pin) async {
    final enableBtn = find.widgetWithText(FilledButton, 'Enable');
    await tester.ensureVisible(enableBtn);
    await tester.pumpAndSettle();
    await tester.tap(enableBtn);
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), pin);
    await tester.enterText(fields.at(1), pin);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Enable'),
      ),
    );
    // Pump frame-by-frame to catch exit-animation disposal assertions!
    await waitForAsync(tester, untilVisible: find.text('PIN lock enabled'));
    expect(find.byType(AlertDialog), findsNothing);
  }

  Future<void> openPinMenu(WidgetTester tester) async {
    final menuBtn = find.descendant(
      of: find.byType(PopupMenuButton<String>),
      matching: find.byType(IconButton),
    );
    await tester.ensureVisible(menuBtn);
    await tester.pumpAndSettle();
    await tester.tap(menuBtn);
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.runAsync(db.close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('first-time PIN creation, confirmation, and snackbar without error', (
    tester,
  ) async {
    final store = InMemorySecureKeyValueStore();
    final db = await pumpApp(tester, store: store);
    await openSettings(tester);
    await enablePin(tester, '1234');
    expect(find.text('PIN lock enabled'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await disposeApp(tester, db);
  });

  testWidgets('change PIN, wrong current PIN, disable PIN, and re-enable PIN', (
    tester,
  ) async {
    final store = InMemorySecureKeyValueStore();
    final db = await pumpApp(tester, store: store);
    await openSettings(tester);
    await enablePin(tester, '1234');

    // Change PIN with wrong current PIN.
    await openPinMenu(tester);
    await tester.tap(find.text('Change PIN'));
    await tester.pumpAndSettle();
    var fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '9999');
    await tester.enterText(fields.at(1), '5678');
    await tester.enterText(fields.at(2), '5678');
    await tester.tap(find.text('Update'));
    await waitForAsync(
      tester,
      untilVisible: find.textContaining('Incorrect PIN'),
    );
    expect(find.text('PIN updated.'), findsNothing);
    expect(tester.takeException(), isNull);

    // Dismiss snackbar so the next snackbar appears immediately.
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .clearSnackBars();
    await tester.pumpAndSettle();

    // Change PIN with correct current PIN.
    await openPinMenu(tester);
    await tester.tap(find.text('Change PIN'));
    await tester.pumpAndSettle();
    fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '1234');
    await tester.enterText(fields.at(1), '5678');
    await tester.enterText(fields.at(2), '5678');
    await tester.tap(find.text('Update'));
    await waitForAsync(tester, untilVisible: find.text('PIN updated.'));
    expect(find.text('PIN updated.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Disable PIN.
    await openPinMenu(tester);
    await tester.tap(find.text('Disable PIN'));
    await tester.pumpAndSettle();
    fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '5678');
    await tester.tap(find.text('Disable'));
    await waitForAsync(tester, untilVisible: find.text('PIN lock disabled'));
    expect(find.text('PIN lock disabled'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Re-enable PIN.
    await enablePin(tester, '4321');
    expect(find.text('PIN lock enabled'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeApp(tester, db);
  });

  testWidgets('lock, unlock, and biometric fallback to PIN transitions', (
    tester,
  ) async {
    final store = InMemorySecureKeyValueStore();
    final biometrics = _MockBiometrics(available: true, authResult: false);
    final db = await pumpApp(tester, store: store, biometrics: biometrics);
    await openSettings(tester);
    await enablePin(tester, '2468');

    // Verify mismatch validation does not crash.
    await openPinMenu(tester);
    await tester.tap(find.text('Change PIN'));
    await tester.pumpAndSettle();
    var fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '2468');
    await tester.enterText(fields.at(1), '1111');
    await tester.enterText(fields.at(2), '2222');
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(find.text('New PIN entries do not match.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Lock now -> LockScreen mounts, protected screens unmounted.
    await openPinMenu(tester);
    await tester.tap(find.text('Lock now'));
    await tester.pumpAndSettle();
    expect(find.text('DayForge Locked'), findsOneWidget);

    // Unlock with PIN.
    await tester.enterText(find.byType(TextField), '2468');
    await tester.tap(find.text('Unlock'));
    await waitForAsync(tester, untilVisible: find.text('DayForge'));
    expect(find.text('DayForge Locked'), findsNothing);
    expect(tester.takeException(), isNull);

    // Navigate back to Settings (AppShell mounts fresh on Home after unlock).
    await openSettings(tester);

    // Enable biometrics, lock, trigger failed biometric -> falls back cleanly to PIN.
    final bioSwitch = find.widgetWithText(SwitchListTile, 'Biometric unlock');
    await tester.ensureVisible(bioSwitch);
    await tester.pumpAndSettle();
    // authResult is false initially -> confirm fails safely with no crash.
    await tester.tap(bioSwitch);
    await waitForAsync(tester);
    expect(tester.takeException(), isNull);

    // Now allow biometric setup, then simulate biometric failure on unlock.
    biometrics.authResult = true;
    await tester.tap(bioSwitch);
    await waitForAsync(tester);
    biometrics.authResult = false;

    await openPinMenu(tester);
    await tester.tap(find.text('Lock now'));
    await tester.pumpAndSettle();
    expect(find.text('DayForge Locked'), findsOneWidget);
    await waitForAsync(
      tester,
      untilVisible: find.text(
        'Biometric unlock cancelled or failed. Use your PIN.',
      ),
    );
    expect(
      find.text('Biometric unlock cancelled or failed. Use your PIN.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '2468');
    await tester.tap(find.text('Unlock'));
    await waitForAsync(tester, untilVisible: find.text('DayForge'));
    expect(find.text('DayForge Locked'), findsNothing);
    expect(tester.takeException(), isNull);

    await disposeApp(tester, db);
  });

  testWidgets('rapid open/cancel/reopen PIN dialogs and disposal during async op', (
    tester,
  ) async {
    final store = InMemorySecureKeyValueStore();
    final db = await pumpApp(tester, store: store);
    await openSettings(tester);

    // Rapid open/cancel/reopen Enable PIN dialog 3 times.
    for (var i = 0; i < 3; i++) {
      final enableBtn = find.widgetWithText(FilledButton, 'Enable');
      await tester.ensureVisible(enableBtn);
      await tester.pump();
      await tester.tap(enableBtn);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Start PIN enable, immediately navigate/unmount before async completes.
    final enableBtn = find.widgetWithText(FilledButton, 'Enable');
    await tester.ensureVisible(enableBtn);
    await tester.pumpAndSettle();
    await tester.tap(enableBtn);
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '2468');
    await tester.enterText(fields.at(1), '2468');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Enable'),
      ),
    );
    await tester.pump();
    // Unmount entire app immediately mid-transition/mid-async.
    await disposeApp(tester, db);
    expect(tester.takeException(), isNull);
  });
}
