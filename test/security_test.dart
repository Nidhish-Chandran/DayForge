import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/app_theme_mode.dart';
import 'package:dayforge/models/focus_models.dart';
import 'package:dayforge/models/habit_models.dart';
import 'package:dayforge/models/security_models.dart';
import 'package:dayforge/models/task_models.dart';
import 'package:dayforge/providers/security_provider.dart';
import 'package:dayforge/providers/services_provider.dart';
import 'package:dayforge/repositories/focus_repository.dart';
import 'package:dayforge/repositories/habit_repository.dart';
import 'package:dayforge/repositories/settings_repository.dart';
import 'package:dayforge/repositories/task_repository.dart';
import 'package:dayforge/services/backup_service.dart';
import 'package:dayforge/services/biometric_service.dart';
import 'package:dayforge/services/database_migration_service.dart';
import 'package:dayforge/services/encryption_service.dart';
import 'package:dayforge/services/pin_service.dart';
import 'package:dayforge/services/secure_storage_service.dart';

class _FakeBiometricAuthenticator implements BiometricAuthenticator {
  _FakeBiometricAuthenticator({
    required this.availability,
    required this.authResult,
  });

  BiometricAvailability availability;
  bool authResult;
  int authenticateCalls = 0;

  @override
  Future<BiometricAvailability> checkAvailability() async => availability;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authenticateCalls++;
    return authResult;
  }
}

void main() {
  // Fast Argon2id parameters strictly for automated tests (production defaults
  // remain 19456 KiB / 2 iterations / parallelism 1).
  PinService createTestPinService(SecureKeyValueStore store) {
    return PinService(store, memoryKiB: 1024, iterations: 1, parallelism: 1);
  }

  DayForgeBackupService createTestBackupService() {
    return const DayForgeBackupService(
      memoryKiB: 1024,
      iterations: 1,
      parallelism: 1,
    );
  }

  group('PIN lock service', () {
    test('creates, verifies, rejects wrong PIN, changes, and disables', () async {
      final store = InMemorySecureKeyValueStore();
      final pinService = createTestPinService(store);

      expect(await pinService.isPinEnabled(), isFalse);
      await pinService.setPin('123456');
      expect(await pinService.isPinEnabled(), isTrue);

      // Verifier never contains plaintext PIN.
      final stored = await store.read(key: 'dayforge_pin_verifier_v1');
      expect(stored, isNotNull);
      expect(stored!.contains('123456'), isFalse);

      // Correct & wrong PIN checks.
      expect((await pinService.verifyPin('123456')).success, isTrue);
      final wrong = await pinService.verifyPin('654321');
      expect(wrong.success, isFalse);
      expect(wrong.failedAttempts, 1);

      // Change requires correct current PIN.
      final badChange = await pinService.changePin(
        currentPin: '0000',
        newPin: '9999',
      );
      expect(badChange.success, isFalse);

      final goodChange = await pinService.changePin(
        currentPin: '123456',
        newPin: '987654',
      );
      expect(goodChange.success, isTrue);
      expect((await pinService.verifyPin('123456')).success, isFalse);
      expect((await pinService.verifyPin('987654')).success, isTrue);

      // Disable requires correct current PIN.
      expect((await pinService.disablePin(currentPin: '123456')).success, isFalse);
      expect((await pinService.disablePin(currentPin: '987654')).success, isTrue);
      expect(await pinService.isPinEnabled(), isFalse);
    });

    test('throttles repeated failed attempts with increasing lockout', () async {
      final store = InMemorySecureKeyValueStore();
      final pinService = createTestPinService(store);
      final t0 = DateTime(2026, 12, 22, 12, 0, 0);
      await pinService.setPin('4321');

      for (var i = 1; i <= 4; i++) {
        final r = await pinService.verifyPin('0000', nowOverride: t0);
        expect(r.success, isFalse);
        expect(r.lockedUntil, isNull);
        expect(r.failedAttempts, i);
      }

      // 5th failure triggers 30s lockout.
      final fifth = await pinService.verifyPin('0000', nowOverride: t0);
      expect(fifth.lockedUntil, t0.add(const Duration(seconds: 30)));

      // Even the correct PIN is rejected while locked out.
      final duringLockout = await pinService.verifyPin(
        '4321',
        nowOverride: t0.add(const Duration(seconds: 10)),
      );
      expect(duringLockout.success, isFalse);
      expect(duringLockout.message, contains('Too many failed attempts'));

      // After lockout expires, correct PIN succeeds and resets counter.
      final afterLockout = await pinService.verifyPin(
        '4321',
        nowOverride: t0.add(const Duration(seconds: 31)),
      );
      expect(afterLockout.success, isTrue);
      expect(afterLockout.failedAttempts, 0);
    });
  });

  group('Biometric authentication & AppLockController', () {
    test(
      'requires PIN first, handles available/unavailable/fail/success & '
      'PIN fallback',
      () async {
        final store = InMemorySecureKeyValueStore();
        final fakeBio = _FakeBiometricAuthenticator(
          availability: const BiometricAvailability(
            isDeviceSupported: true,
            canCheckBiometrics: true,
            enrolledBiometrics: [BiometricType.fingerprint],
          ),
          authResult: true,
        );

        final container = ProviderContainer(
          overrides: [
            secureStorageServiceProvider.overrideWithValue(store),
            pinServiceProvider.overrideWithValue(createTestPinService(store)),
            biometricServiceProvider.overrideWithValue(fakeBio),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(appLockControllerProvider.notifier);
        await controller.initialize();

        // Cannot enable biometrics before PIN.
        expect(
          () => controller.setBiometricsEnabled(true),
          throwsA(isA<SecurityException>()),
        );

        await controller.enablePin('2468');
        await controller.setBiometricsEnabled(true);
        expect(
          container.read(appLockControllerProvider).config.biometricsEnabled,
          isTrue,
        );

        // Lock and fail biometrics -> remains locked (never treats availability as auth).
        controller.lockNow();
        fakeBio.authResult = false;
        expect(await controller.unlockWithBiometrics(), isFalse);
        expect(container.read(appLockControllerProvider).isLocked, isTrue);

        // PIN fallback unlocks successfully.
        final pinUnlock = await controller.unlockWithPin('2468');
        expect(pinUnlock.success, isTrue);
        expect(container.read(appLockControllerProvider).isLocked, isFalse);

        // Biometric success unlocks.
        controller.lockNow();
        fakeBio.authResult = true;
        expect(await controller.unlockWithBiometrics(), isTrue);
        expect(container.read(appLockControllerProvider).isLocked, isFalse);

        // Unavailable biometrics disables cleanly on re-init.
        fakeBio.availability = const BiometricAvailability(
          isDeviceSupported: false,
          canCheckBiometrics: false,
          enrolledBiometrics: [],
        );
        await controller.initialize();
        expect(
          container.read(appLockControllerProvider).config.biometricsEnabled,
          isFalse,
        );
      },
    );
  });

  group('Real SQLCipher encryption & migration integration', () {
    test('reports real SQLCipher cipher_version', () {
      final db = sqlite3.openInMemory();
      try {
        final version = DatabaseKeyManager.readCipherVersion(db);
        expect(version, isNotNull);
        expect(version!.isNotEmpty, isTrue);
      } finally {
        db.close();
      }
    });

    test(
      'creates encrypted DB, reopens with correct key, rejects wrong key',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('dayforge_sqlcipher_');
        final file = File(p.join(tempDir.path, 'enc.sqlite'));
        final correctKey = DatabaseKeyManager.generateHexKey();
        final wrongKey = DatabaseKeyManager.generateHexKey();

        try {
          final db = sqlite3.open(file.path);
          DatabaseKeyManager.applyRawKey(db, correctKey);
          db.execute('CREATE TABLE secrets (id INTEGER PRIMARY KEY, val TEXT);');
          db.execute("INSERT INTO secrets VALUES (1, 'private-data');");
          db.close();

          // Raw file must NOT have plaintext SQLite header or plaintext payload.
          expect(DatabaseMigrationService.hasPlaintextHeaderSync(file), isFalse);
          final rawText = String.fromCharCodes(await file.readAsBytes());
          expect(rawText.contains('private-data'), isFalse);

          // Correct key reads cleanly.
          final reopened = sqlite3.open(file.path);
          DatabaseKeyManager.applyRawKey(reopened, correctKey);
          expect(
            reopened.select('SELECT val FROM secrets;').first['val'],
            'private-data',
          );
          reopened.close();

          // Wrong key fails safely.
          final badOpen = sqlite3.open(file.path);
          try {
            DatabaseKeyManager.applyRawKey(badOpen, wrongKey);
            expect(
              () => badOpen.select('SELECT val FROM secrets;'),
              throwsA(isA<SqliteException>()),
            );
          } finally {
            badOpen.close();
          }
        } finally {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        }
      },
    );

    test(
      'migrates plaintext DB to SQLCipher, recovers stale .tmp, preserves data & FKs',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('dayforge_migration_');
        final legacyFile = File(
          p.join(tempDir.path, DatabaseMigrationService.legacyPlaintextName),
        );
        final staleTemp = File(
          p.join(
            tempDir.path,
            '${DatabaseMigrationService.encryptedFileName}.tmp',
          ),
        );
        final hexKey = DatabaseKeyManager.generateHexKey();

        try {
          // Seed plaintext Drift DB (schema v4).
          final plainDb = AppDatabase(NativeDatabase(legacyFile));
          await SettingsRepository(plainDb)
              .saveThemePreference(AppThemePreference.light);
          final habitId = await HabitRepository(plainDb).createHabit(
            HabitDraft(
              title: 'Morning Walk',
              scheduleType: HabitScheduleType.daily,
              targetDurationMinutes: 30,
              startDate: DateTime(2026, 12, 22),
            ),
            today: DateTime(2026, 12, 22),
          );
          await TaskRepository(plainDb).createTask(
            TaskDraft(
              title: 'File report',
              scheduledDate: DateTime(2026, 12, 22),
              subtasks: const [TaskSubtaskDraft(title: 'Attach PDF')],
            ),
          );
          await FocusRepository(plainDb).startSession(
            sessionKey: 'sess_mig_1',
            sessionType: FocusSessionType.focus,
            plannedDurationSeconds: 1500,
            now: DateTime(2026, 12, 22, 9, 0),
            linkedHabitId: habitId,
          );
          await plainDb.close();

          // Simulate interrupted migration leaving a corrupt .tmp file behind.
          await staleTemp.writeAsString('interrupted-garbage');

          final encryptedFile =
              await DatabaseMigrationService.prepareEncryptedDatabase(
                directory: tempDir,
                hexKey: hexKey,
              );

          expect(await staleTemp.exists(), isFalse);
          expect(await encryptedFile.exists(), isTrue);
          expect(await legacyFile.exists(), isFalse);
          expect(
            DatabaseMigrationService.hasPlaintextHeaderSync(encryptedFile),
            isFalse,
          );

          // Open migrated encrypted DB with Drift and verify all data intact.
          final encDb = AppDatabase(
            NativeDatabase(
              encryptedFile,
              setup: (raw) => DatabaseKeyManager.applyRawKey(raw, hexKey),
            ),
          );
          expect(
            await SettingsRepository(encDb).readThemePreference(),
            AppThemePreference.light,
          );
          final habits = await encDb.select(encDb.habits).get();
          final tasks = await encDb.select(encDb.tasks).get();
          final subtasks = await encDb.select(encDb.taskSubtasks).get();
          final sessions = await encDb.select(encDb.focusSessions).get();
          expect(habits.single.title, 'Morning Walk');
          expect(tasks.single.title, 'File report');
          expect(subtasks.single.title, 'Attach PDF');
          expect(sessions.single.sessionKey, 'sess_mig_1');
          await encDb.close();
        } finally {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        }
      },
    );
  });

  group('Encrypted manual backup & restore', () {
    test(
      'creates authenticated .dfbk backup, rejects wrong password/tampering/'
      'bad version, and restores all DayForge data safely',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('dayforge_backup_');
        final sourceEncFile = File(p.join(tempDir.path, 'source_enc.sqlite'));
        final restoreEncFile = File(p.join(tempDir.path, 'restore_enc.sqlite'));
        final dbKey = DatabaseKeyManager.generateHexKey();
        final backupService = createTestBackupService();

        try {
          // Populate source encrypted DB with all record types.
          final sourceDb = AppDatabase(
            NativeDatabase(
              sourceEncFile,
              setup: (raw) => DatabaseKeyManager.applyRawKey(raw, dbKey),
            ),
          );
          await SettingsRepository(sourceDb)
              .saveThemePreference(AppThemePreference.light);
          final habitCat =
              await HabitRepository(sourceDb).createCategory(name: 'Health');
          final habitId = await HabitRepository(sourceDb).createHabit(
            HabitDraft(
              title: 'Java Learning',
              categoryId: habitCat.id,
              scheduleType: HabitScheduleType.weekdays,
              targetDurationMinutes: 60,
              startDate: DateTime(2026, 12, 22),
            ),
            today: DateTime(2026, 12, 22),
          );
          final taskCat =
              await TaskRepository(sourceDb).createCategory(name: 'Work');
          final taskId = await TaskRepository(sourceDb).createTask(
            TaskDraft(
              title: 'Deploy update',
              categoryId: taskCat.id,
              scheduledDate: DateTime(2026, 12, 22),
              priority: TaskPriority.high,
              estimatedDurationMinutes: 45,
              subtasks: const [TaskSubtaskDraft(title: 'Run checks')],
            ),
          );
          await FocusRepository(sourceDb).startSession(
            sessionKey: 'backup_focus_1',
            sessionType: FocusSessionType.focus,
            plannedDurationSeconds: 1500,
            now: DateTime(2026, 12, 22, 10, 0),
            linkedHabitId: habitId,
            linkedTaskId: taskId,
          );
          await sourceDb.close();

          // Export encrypted backup bytes.
          final backupBytes = await backupService.exportEncryptedBackupFromFile(
            encryptedDbFile: sourceEncFile,
            dbHexKey: dbKey,
            tempDirectory: tempDir,
            password: 'StrongPassword123!',
            schemaVersion: 4,
          );

          // Wrong password rejected.
          expect(
            () => backupService.decryptAndVerifyBackup(
              backupBytes: backupBytes,
              password: 'WrongPassword!',
              maxSupportedSchemaVersion: 4,
            ),
            throwsA(isA<SecurityException>()),
          );

          // Tampered ciphertext rejected.
          final tampered = Uint8List.fromList(backupBytes);
          tampered[tampered.length - 1] ^= 0xFF;
          expect(
            () => backupService.decryptAndVerifyBackup(
              backupBytes: tampered,
              password: 'StrongPassword123!',
              maxSupportedSchemaVersion: 4,
            ),
            throwsA(isA<SecurityException>()),
          );

          // Unsupported schema version rejected.
          expect(
            () => backupService.decryptAndVerifyBackup(
              backupBytes: backupBytes,
              password: 'StrongPassword123!',
              maxSupportedSchemaVersion: 3,
            ),
            throwsA(isA<SecurityException>()),
          );

          // Seed a separate existing DB and verify failed restore preserves it.
          final existingDb = AppDatabase(
            NativeDatabase(
              restoreEncFile,
              setup: (raw) => DatabaseKeyManager.applyRawKey(raw, dbKey),
            ),
          );
          await TaskRepository(existingDb).createTask(
            TaskDraft(
              title: 'Existing Keep Me',
              scheduledDate: DateTime(2026, 12, 22),
            ),
          );
          await existingDb.close();

          expect(
            () => backupService.restoreEncryptedBackupIntoFile(
              backupBytes: backupBytes,
              password: 'WrongPassword!',
              activeEncryptedDbFile: restoreEncFile,
              dbHexKey: dbKey,
              tempDirectory: tempDir,
              maxSupportedSchemaVersion: 4,
            ),
            throwsA(isA<SecurityException>()),
          );

          final preservedDb = AppDatabase(
            NativeDatabase(
              restoreEncFile,
              setup: (raw) => DatabaseKeyManager.applyRawKey(raw, dbKey),
            ),
          );
          expect(
            (await preservedDb.select(preservedDb.tasks).get()).single.title,
            'Existing Keep Me',
          );
          await preservedDb.close();

          // Correct password restores all records cleanly.
          final meta = await backupService.restoreEncryptedBackupIntoFile(
            backupBytes: backupBytes,
            password: 'StrongPassword123!',
            activeEncryptedDbFile: restoreEncFile,
            dbHexKey: dbKey,
            tempDirectory: tempDir,
            maxSupportedSchemaVersion: 4,
          );
          expect(meta.formatVersion, 1);
          expect(meta.schemaVersion, 4);

          final restoredDb = AppDatabase(
            NativeDatabase(
              restoreEncFile,
              setup: (raw) => DatabaseKeyManager.applyRawKey(raw, dbKey),
            ),
          );
          expect(
            await SettingsRepository(restoredDb).readThemePreference(),
            AppThemePreference.light,
          );
          expect(
            (await restoredDb.select(restoredDb.categories).get()).length,
            2,
          );
          expect(
            (await restoredDb.select(restoredDb.habits).get()).single.title,
            'Java Learning',
          );
          expect(
            (await restoredDb.select(restoredDb.tasks).get()).single.title,
            'Deploy update',
          );
          expect(
            (await restoredDb.select(restoredDb.taskSubtasks).get())
                .single
                .title,
            'Run checks',
          );
          expect(
            (await restoredDb.select(restoredDb.focusSessions).get())
                .single
                .sessionKey,
            'backup_focus_1',
          );
          await restoredDb.close();
        } finally {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        }
      },
    );
  });

  group('Auto-lock file picker suspension & security status consistency', () {
    test(
      'suspends auto-lock during bounded picker window, resumes afterwards, '
      'and still locks on prolonged backgrounding or after error',
      () async {
        final store = InMemorySecureKeyValueStore();
        final container = ProviderContainer(
          overrides: [
            secureStorageServiceProvider.overrideWithValue(store),
            pinServiceProvider.overrideWithValue(createTestPinService(store)),
            biometricServiceProvider.overrideWithValue(
              _FakeBiometricAuthenticator(
                availability: const BiometricAvailability(
                  isDeviceSupported: false,
                  canCheckBiometrics: false,
                  enrolledBiometrics: [],
                ),
                authResult: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(appLockControllerProvider.notifier);
        await controller.initialize();
        await controller.enablePin('2468');
        expect(container.read(appLockControllerProvider).isLocked, isFalse);

        final t0 = DateTime(2026, 12, 23, 10, 0, 0);

        // 1. Inside active picker window (30s <= 2m): does NOT lock on resume.
        await controller.runWithFilePickerSuspension(
          () async {
            controller.onAppBackgrounded(nowOverride: t0);
            controller.onAppResumed(
              nowOverride: t0.add(const Duration(seconds: 30)),
            );
            expect(container.read(appLockControllerProvider).isLocked, isFalse);
          },
          nowOverride: t0,
        );
        expect(controller.isExternalFilePickerActive, isFalse);

        // 2. Normal background after picker finishes: DOES lock immediately.
        controller.onAppBackgrounded(nowOverride: t0.add(const Duration(minutes: 1)));
        controller.onAppResumed(nowOverride: t0.add(const Duration(minutes: 1, seconds: 1)));
        expect(container.read(appLockControllerProvider).isLocked, isTrue);

        // Unlock again and verify exception inside picker restores auto-lock.
        await controller.unlockWithPin('2468');
        expect(container.read(appLockControllerProvider).isLocked, isFalse);
        await expectLater(
          controller.runWithFilePickerSuspension(
            () async => throw StateError('Picker cancelled/failed'),
            nowOverride: t0,
          ),
          throwsStateError,
        );
        expect(controller.isExternalFilePickerActive, isFalse);
        controller.onAppBackgrounded(nowOverride: t0);
        controller.onAppResumed(nowOverride: t0.add(const Duration(seconds: 1)));
        expect(container.read(appLockControllerProvider).isLocked, isTrue);

        // 3. Prolonged background (> 2m) while picker active STILL locks!
        await controller.unlockWithPin('2468');
        await controller.runWithFilePickerSuspension(
          () async {
            controller.onAppBackgrounded(nowOverride: t0);
            controller.onAppResumed(
              nowOverride: t0.add(const Duration(minutes: 3)),
            );
            expect(container.read(appLockControllerProvider).isLocked, isTrue);
          },
          nowOverride: t0,
        );
      },
    );

    test('securityCapabilitiesProvider never reports stale Scaffolded label', () async {
      final store = InMemorySecureKeyValueStore();
      final container = ProviderContainer(
        overrides: [
          secureStorageServiceProvider.overrideWithValue(store),
          pinServiceProvider.overrideWithValue(createTestPinService(store)),
          databaseEncryptionStatusProvider.overrideWith(
            (ref) async => const SqlCipherEncryptionService(
              cipherVersion: '4.21.0 community',
            ),
          ),
          biometricServiceProvider.overrideWithValue(
            _FakeBiometricAuthenticator(
              availability: const BiometricAvailability(
                isDeviceSupported: false,
                canCheckBiometrics: false,
                enrolledBiometrics: [],
              ),
              authResult: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(appLockControllerProvider.notifier).initialize();
      final caps = container.read(securityCapabilitiesProvider);
      expect(caps.any((c) => c.state.label == 'Scaffolded'), isFalse);
      final bio = caps.firstWhere((c) => c.title == 'Biometric authentication');
      expect(bio.state.label, 'Ready');
    });
  });
}
