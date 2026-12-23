/// Auto-lock timeout options after the app moves to the background.
enum AutoLockTimeout {
  immediate(seconds: 0, label: 'Immediately'),
  seconds30(seconds: 30, label: 'After 30 seconds'),
  minute1(seconds: 60, label: 'After 1 minute'),
  minutes5(seconds: 300, label: 'After 5 minutes'),
  minutes15(seconds: 900, label: 'After 15 minutes');

  const AutoLockTimeout({required this.seconds, required this.label});

  final int seconds;
  final String label;

  static AutoLockTimeout fromSeconds(int? seconds) {
    for (final option in AutoLockTimeout.values) {
      if (option.seconds == seconds) return option;
    }
    return AutoLockTimeout.immediate;
  }
}

/// Result returned when verifying a user-entered PIN.
class PinVerificationResult {
  const PinVerificationResult({
    required this.success,
    required this.failedAttempts,
    this.lockedUntil,
    this.message,
  });

  final bool success;
  final int failedAttempts;
  final DateTime? lockedUntil;
  final String? message;

  bool isLockedAt(DateTime now) =>
      lockedUntil != null && lockedUntil!.isAfter(now);

  Duration remainingLockout(DateTime now) {
    if (!isLockedAt(now)) return Duration.zero;
    return lockedUntil!.difference(now);
  }
}

/// Current snapshot of security configuration used by the lock gate & Settings.
class SecurityConfig {
  const SecurityConfig({
    this.pinEnabled = false,
    this.biometricsEnabled = false,
    this.autoLockTimeout = AutoLockTimeout.immediate,
    this.lastBackupAt,
  });

  final bool pinEnabled;
  final bool biometricsEnabled;
  final AutoLockTimeout autoLockTimeout;
  final DateTime? lastBackupAt;

  SecurityConfig copyWith({
    bool? pinEnabled,
    bool? biometricsEnabled,
    AutoLockTimeout? autoLockTimeout,
    DateTime? lastBackupAt,
    bool clearLastBackupAt = false,
  }) {
    return SecurityConfig(
      pinEnabled: pinEnabled ?? this.pinEnabled,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      autoLockTimeout: autoLockTimeout ?? this.autoLockTimeout,
      lastBackupAt:
          clearLastBackupAt ? null : (lastBackupAt ?? this.lastBackupAt),
    );
  }
}

/// Structured exception for security, encryption, migration, and backup failures.
class SecurityException implements Exception {
  const SecurityException(this.message);

  final String message;

  @override
  String toString() => message;
}
