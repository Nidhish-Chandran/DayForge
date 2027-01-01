import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/security_models.dart';
import '../services/backup_service.dart';
import '../services/biometric_service.dart';
import '../services/database_migration_service.dart';
import '../services/encryption_service.dart';
import '../services/pin_service.dart';
import '../services/secure_storage_service.dart';
import '../services/security_settings_store.dart';
import 'database_provider.dart';

final secureStorageServiceProvider = Provider<SecureKeyValueStore>((ref) {
  return SecureStorageService();
});

final pinServiceProvider = Provider<PinService>((ref) {
  return PinService(ref.watch(secureStorageServiceProvider));
});

final securitySettingsStoreProvider = Provider<SecuritySettingsStore>((ref) {
  return SecuritySettingsStore(ref.watch(secureStorageServiceProvider));
});

final databaseKeyManagerProvider = Provider<DatabaseKeyManager>((ref) {
  return DatabaseKeyManager(ref.watch(secureStorageServiceProvider));
});

final biometricServiceProvider = Provider<BiometricAuthenticator>((ref) {
  return BiometricService();
});

final backupServiceProvider = Provider<EncryptedBackupService>((ref) {
  if (kIsWeb) return const UnsupportedWebBackupService();
  return const DayForgeBackupService();
});

/// Inspects the actual running database engine (`PRAGMA cipher_version`).
final databaseEncryptionStatusProvider = FutureProvider<DatabaseEncryptionService>(
  (ref) async {
    if (kIsWeb) {
      return const UnencryptedDatabaseService();
    }
    try {
      final db = ref.watch(appDatabaseProvider);
      final rows = await db.customSelect('PRAGMA cipher_version;').get();
      if (rows.isEmpty) {
        return const UnencryptedDatabaseService(
          reason: 'SQLCipher PRAGMA cipher_version returned no result.',
        );
      }
      final cipherVersion = rows.first.data.values.first?.toString();
      return SqlCipherEncryptionService(cipherVersion: cipherVersion);
    } catch (_) {
      return const UnencryptedDatabaseService(
        reason: 'Unable to verify SQLCipher encryption on this runtime.',
      );
    }
  },
);

/// Current biometric hardware & enrollment availability.
final biometricAvailabilityProvider = FutureProvider<BiometricAvailability>((
  ref,
) {
  return ref.watch(biometricServiceProvider).checkAvailability();
});

/// Live runtime state managed by [AppLockController].
class AppLockState {
  const AppLockState({
    this.isInitialized = false,
    this.isLocked = false,
    this.config = const SecurityConfig(),
    this.biometricNotice,
  });

  final bool isInitialized;
  final bool isLocked;
  final SecurityConfig config;
  final String? biometricNotice;

  AppLockState copyWith({
    bool? isInitialized,
    bool? isLocked,
    SecurityConfig? config,
    String? biometricNotice,
    bool clearBiometricNotice = false,
  }) {
    return AppLockState(
      isInitialized: isInitialized ?? this.isInitialized,
      isLocked: isLocked ?? this.isLocked,
      config: config ?? this.config,
      biometricNotice:
          clearBiometricNotice ? null : (biometricNotice ?? this.biometricNotice),
    );
  }
}

/// Coordinates PIN lock, biometric unlock, auto-lock timeout, and backup/restore.
class AppLockController extends Notifier<AppLockState> {
  /// Upper bound for suspending auto-lock while an external Android SAF file
  /// picker is open, preventing prolonged backgrounding from becoming a bypass.
  static const Duration maxFilePickerSuspension = Duration(minutes: 2);

  DateTime? _backgroundedAt;
  bool _isExternalFilePickerActive = false;
  DateTime? _filePickerStartedAt;

  /// True while an external backup/restore file picker operation is active.
  bool get isExternalFilePickerActive => _isExternalFilePickerActive;

  @override
  AppLockState build() {
    Future.microtask(initialize);
    return const AppLockState();
  }

  Future<void> initialize() async {
    final pinService = ref.read(pinServiceProvider);
    final store = ref.read(securitySettingsStoreProvider);
    final biometrics = ref.read(biometricServiceProvider);

    final pinEnabled = await pinService.isPinEnabled();
    var biometricsEnabled = pinEnabled && await store.readBiometricsEnabled();
    final autoLockTimeout = await store.readAutoLockTimeout();
    final lastBackupAt = await store.readLastBackupAt();
    String? notice;

    if (biometricsEnabled) {
      try {
        final availability = await biometrics.checkAvailability();
        final savedSig = await store.readBiometricEnrollmentSignature();
        if (!availability.isAvailable) {
          biometricsEnabled = false;
          await store.setBiometricsEnabled(enabled: false);
          notice =
              'Biometric unlock was disabled because biometrics are no longer '
              'available or enrolled.';
        } else if (savedSig != null &&
            savedSig.isNotEmpty &&
            savedSig != availability.enrollmentSignature) {
          biometricsEnabled = false;
          await store.setBiometricsEnabled(enabled: false);
          notice =
              'Biometric enrollment changed. Enter your PIN and re-enable '
              'biometric unlock in Settings.';
        }
      } catch (_) {
        // Fall back safely to PIN without hanging startup initialization.
        biometricsEnabled = false;
        notice =
            'Biometric check failed during startup. Enter your PIN to unlock.';
      }
    }

    if (!ref.mounted) return;
    state = AppLockState(
      isInitialized: true,
      isLocked: pinEnabled,
      config: SecurityConfig(
        pinEnabled: pinEnabled,
        biometricsEnabled: biometricsEnabled,
        autoLockTimeout: autoLockTimeout,
        lastBackupAt: lastBackupAt,
      ),
      biometricNotice: notice,
    );
  }

  void onAppBackgrounded({DateTime? nowOverride}) {
    if (!state.config.pinEnabled || state.isLocked) return;
    _backgroundedAt = nowOverride ?? DateTime.now();
  }

  void onAppResumed({DateTime? nowOverride}) {
    if (!state.config.pinEnabled) {
      _backgroundedAt = null;
      return;
    }
    final now = nowOverride ?? DateTime.now();
    final leftAt = _backgroundedAt;
    _backgroundedAt = null;
    if (leftAt == null) return;

    if (_isExternalFilePickerActive &&
        !state.isLocked &&
        _filePickerStartedAt != null &&
        now.difference(_filePickerStartedAt!) <= maxFilePickerSuspension) {
      // Android SAF pauses the activity while the user picks a backup file.
      // Only suppress locking within the bounded picker grace period.
      return;
    }

    final elapsed = now.difference(leftAt);
    if (elapsed.inSeconds >= state.config.autoLockTimeout.seconds) {
      state = state.copyWith(isLocked: true);
    }
  }

  /// Runs [action] while temporarily suspending auto-lock for external file
  /// picker UI. Always restores normal auto-lock on completion, cancel, or error.
  Future<T> runWithFilePickerSuspension<T>(
    Future<T> Function() action, {
    DateTime? nowOverride,
  }) async {
    final startedAt = nowOverride ?? DateTime.now();
    _isExternalFilePickerActive = true;
    _filePickerStartedAt = startedAt;
    try {
      return await action();
    } finally {
      final finishedAt = nowOverride ?? DateTime.now();
      final withinGrace =
          finishedAt.difference(startedAt) <= maxFilePickerSuspension;
      _isExternalFilePickerActive = false;
      _filePickerStartedAt = null;
      // Clear _backgroundedAt only when returning within the grace window so
      // a long background pause still locks on the next resume.
      if (withinGrace) {
        _backgroundedAt = null;
      }
    }
  }

  void lockNow() {
    if (state.config.pinEnabled) {
      state = state.copyWith(isLocked: true);
    }
  }

  Future<PinVerificationResult> unlockWithPin(
    String pin, {
    DateTime? nowOverride,
  }) async {
    final result = await ref
        .read(pinServiceProvider)
        .verifyPin(pin, nowOverride: nowOverride);
    if (result.success && ref.mounted) {
      state = state.copyWith(isLocked: false, clearBiometricNotice: true);
    }
    return result;
  }

  Future<bool> unlockWithBiometrics() async {
    if (!state.config.pinEnabled || !state.config.biometricsEnabled) {
      return false;
    }
    final availability =
        await ref.read(biometricServiceProvider).checkAvailability();
    if (!availability.isAvailable) {
      return false;
    }

    final savedSig = await ref
        .read(securitySettingsStoreProvider)
        .readBiometricEnrollmentSignature();
    if (savedSig != null &&
        savedSig.isNotEmpty &&
        savedSig != availability.enrollmentSignature) {
      await ref
          .read(securitySettingsStoreProvider)
          .setBiometricsEnabled(enabled: false);
      if (ref.mounted) {
        state = state.copyWith(
          config: state.config.copyWith(biometricsEnabled: false),
          biometricNotice:
              'Biometric enrollment changed. Unlock with PIN and re-enable '
              'biometrics in Settings.',
        );
      }
      return false;
    }

    final success = await ref.read(biometricServiceProvider).authenticate(
      localizedReason: 'Unlock DayForge',
    );
    if (success && ref.mounted) {
      state = state.copyWith(isLocked: false, clearBiometricNotice: true);
    }
    return success;
  }

  Future<void> enablePin(String pin) async {
    await ref.read(pinServiceProvider).setPin(pin);
    if (!ref.mounted) return;
    state = state.copyWith(
      config: state.config.copyWith(pinEnabled: true),
      isLocked: false,
    );
  }

  Future<PinVerificationResult> changePin({
    required String currentPin,
    required String newPin,
  }) {
    return ref.read(pinServiceProvider).changePin(
      currentPin: currentPin,
      newPin: newPin,
    );
  }

  Future<PinVerificationResult> disablePin(String currentPin) async {
    final result = await ref.read(pinServiceProvider).disablePin(
      currentPin: currentPin,
    );
    if (result.success) {
      await ref
          .read(securitySettingsStoreProvider)
          .setBiometricsEnabled(enabled: false);
      if (ref.mounted) {
        state = state.copyWith(
          isLocked: false,
          config: state.config.copyWith(
            pinEnabled: false,
            biometricsEnabled: false,
          ),
        );
      }
    }
    return result;
  }

  Future<void> setBiometricsEnabled(bool enabled) async {
    if (enabled && !state.config.pinEnabled) {
      throw const SecurityException(
        'Enable PIN protection before enabling biometric unlock.',
      );
    }
    String? signature;
    if (enabled) {
      final availability =
          await ref.read(biometricServiceProvider).checkAvailability();
      if (!availability.isAvailable) {
        throw const SecurityException(
          'Biometric authentication is not available or enrolled on this device.',
        );
      }
      final authenticated = await ref
          .read(biometricServiceProvider)
          .authenticate(localizedReason: 'Confirm biometrics for DayForge');
      if (!authenticated) {
        throw const SecurityException('Biometric confirmation cancelled.');
      }
      signature = availability.enrollmentSignature;
    }

    await ref.read(securitySettingsStoreProvider).setBiometricsEnabled(
      enabled: enabled,
      enrollmentSignature: signature,
    );
    if (ref.mounted) {
      state = state.copyWith(
        config: state.config.copyWith(biometricsEnabled: enabled),
        clearBiometricNotice: true,
      );
    }
  }

  Future<void> setAutoLockTimeout(AutoLockTimeout timeout) async {
    await ref.read(securitySettingsStoreProvider).setAutoLockTimeout(timeout);
    if (ref.mounted) {
      state = state.copyWith(
        config: state.config.copyWith(autoLockTimeout: timeout),
      );
    }
  }

  /// Creates an encrypted `.dfbk` backup and opens the native save dialog.
  /// Returns `null` if the user cancelled the file picker.
  Future<String?> createEncryptedBackup({required String password}) async {
    final backupService = ref.read(backupServiceProvider);
    if (!backupService.isImplemented) {
      throw const SecurityException(
        'Encrypted backups are not available in browser preview.',
      );
    }

    final docDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();
    final dbFile = File(
      p.join(docDir.path, DatabaseMigrationService.encryptedFileName),
    );
    if (!await dbFile.exists()) {
      throw const SecurityException('No encrypted database file found yet.');
    }

    final hexKey = await ref.read(databaseKeyManagerProvider).getOrCreateKey();
    final schemaVersion = ref.read(appDatabaseProvider).schemaVersion;

    final backupBytes = await backupService.exportEncryptedBackupFromFile(
      encryptedDbFile: dbFile,
      dbHexKey: hexKey,
      tempDirectory: tempDir,
      password: password,
      schemaVersion: schemaVersion,
    );

    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final savedUri = await runWithFilePickerSuspension(
      () => FilePicker.saveFile(
        fileName: 'dayforge_backup_$stamp.dfbk',
        bytes: backupBytes,
        mimeType: 'application/octet-stream',
        dialogTitle: 'Save encrypted DayForge backup',
      ),
    );
    if (savedUri == null) {
      return null;
    }

    final now = DateTime.now();
    await ref.read(securitySettingsStoreProvider).setLastBackupAt(now);
    if (ref.mounted) {
      state = state.copyWith(config: state.config.copyWith(lastBackupAt: now));
    }
    return savedUri.toString();
  }

  /// Picks an existing `.dfbk` backup file and reads its bytes.
  Future<Uint8List?> pickBackupFileBytes() async {
    final picked = await runWithFilePickerSuspension(
      () => FilePicker.pickFile(
        dialogTitle: 'Select encrypted DayForge backup (.dfbk)',
        type: FileType.any,
      ),
    );
    if (picked == null) return null;
    return picked.readAsBytes();
  }

  /// Verifies and safely restores [backupBytes] into the live SQLCipher DB.
  Future<BackupMetadata> restoreEncryptedBackup({
    required Uint8List backupBytes,
    required String password,
  }) async {
    final backupService = ref.read(backupServiceProvider);
    if (!backupService.isImplemented) {
      throw const SecurityException(
        'Encrypted restore is not available in browser preview.',
      );
    }

    final docDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();
    final dbFile = File(
      p.join(docDir.path, DatabaseMigrationService.encryptedFileName),
    );
    final hexKey = await ref.read(databaseKeyManagerProvider).getOrCreateKey();
    final schemaVersion = ref.read(appDatabaseProvider).schemaVersion;

    // Close active database handle before safe file swap.
    await ref.read(appDatabaseProvider).close();
    try {
      final metadata = await backupService.restoreEncryptedBackupIntoFile(
        backupBytes: backupBytes,
        password: password,
        activeEncryptedDbFile: dbFile,
        dbHexKey: hexKey,
        tempDirectory: tempDir,
        maxSupportedSchemaVersion: schemaVersion,
      );
      return metadata;
    } finally {
      // Force Drift provider to reopen the restored (or preserved) database.
      ref.invalidate(appDatabaseProvider);
      ref.invalidate(databaseEncryptionStatusProvider);
    }
  }
}

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);
