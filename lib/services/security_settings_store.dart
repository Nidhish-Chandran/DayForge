import '../models/security_models.dart';
import 'secure_storage_service.dart';

/// Persists non-PIN security metadata in platform secure storage.
class SecuritySettingsStore {
  SecuritySettingsStore(this._store);

  static const String _biometricsEnabledKey = 'dayforge_biometrics_enabled';
  static const String _biometricsSignatureKey =
      'dayforge_biometrics_enrollment_sig';
  static const String _autoLockSecondsKey = 'dayforge_auto_lock_seconds';
  static const String _lastBackupAtKey = 'dayforge_last_backup_at_iso';

  final SecureKeyValueStore _store;

  Future<bool> readBiometricsEnabled() async {
    return (await _store.read(key: _biometricsEnabledKey)) == 'true';
  }

  Future<void> setBiometricsEnabled({
    required bool enabled,
    String? enrollmentSignature,
  }) async {
    await _store.write(key: _biometricsEnabledKey, value: '$enabled');
    if (enabled && enrollmentSignature != null) {
      await _store.write(
        key: _biometricsSignatureKey,
        value: enrollmentSignature,
      );
    } else if (!enabled) {
      await _store.delete(key: _biometricsSignatureKey);
    }
  }

  Future<String?> readBiometricEnrollmentSignature() {
    return _store.read(key: _biometricsSignatureKey);
  }

  Future<AutoLockTimeout> readAutoLockTimeout() async {
    final raw = await _store.read(key: _autoLockSecondsKey);
    return AutoLockTimeout.fromSeconds(int.tryParse(raw ?? ''));
  }

  Future<void> setAutoLockTimeout(AutoLockTimeout timeout) {
    return _store.write(key: _autoLockSecondsKey, value: '${timeout.seconds}');
  }

  Future<DateTime?> readLastBackupAt() async {
    final raw = await _store.read(key: _lastBackupAtKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> setLastBackupAt(DateTime timestamp) {
    return _store.write(
      key: _lastBackupAtKey,
      value: timestamp.toUtc().toIso8601String(),
    );
  }
}
