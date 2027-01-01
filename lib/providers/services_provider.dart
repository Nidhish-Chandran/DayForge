import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/security_status.dart';
import '../services/notification_service.dart';
import 'diary_providers.dart';
import 'security_provider.dart';

export 'security_provider.dart'
    show
        backupServiceProvider,
        biometricServiceProvider,
        databaseEncryptionStatusProvider,
        secureStorageServiceProvider;

final notificationServiceProvider = Provider<NotificationBackend>((ref) {
  return NotificationService();
});

/// Exposes real-time honest security & privacy statuses for Settings.
final securityCapabilitiesProvider = Provider<List<SecurityCapabilityStatus>>((
  ref,
) {
  final lockState = ref.watch(appLockControllerProvider);
  final encryptionAsync = ref.watch(databaseEncryptionStatusProvider);
  final encryption = encryptionAsync.value;
  final bioAvailability = ref.watch(biometricAvailabilityProvider).value;
  final backup = ref.watch(backupServiceProvider);
  final speechAvailability = ref.watch(offlineSpeechAvailabilityProvider).value;

  final SecurityCapabilityState bioState;
  final String bioDescription;
  if (lockState.config.biometricsEnabled) {
    bioState = SecurityCapabilityState.active;
    bioDescription = 'Enabled via Android local_auth with PIN fallback.';
  } else if (!lockState.config.pinEnabled) {
    bioState = SecurityCapabilityState.ready;
    bioDescription =
        'Implemented via Android local_auth. Enable PIN lock first to use biometrics.';
  } else if (bioAvailability != null && !bioAvailability.isAvailable) {
    bioState = SecurityCapabilityState.unavailable;
    bioDescription =
        'Implemented, but unavailable or not enrolled on this device.';
  } else {
    bioState = SecurityCapabilityState.ready;
    bioDescription =
        'Available on this device. Toggle Biometric unlock above to enable.';
  }

  return [
    const SecurityCapabilityStatus(
      title: 'Offline local storage',
      description:
          'Habits, tasks, focus sessions, and diary entries stay on-device. '
          'No accounts, remote APIs, or cloud sync.',
      state: SecurityCapabilityState.active,
    ),
    SecurityCapabilityStatus(
      title: 'On-device voice dictation',
      description: speechAvailability == null
          ? 'Checking Android on-device offline speech engine...'
          : speechAvailability.message,
      state: speechAvailability == null
          ? SecurityCapabilityState.ready
          : speechAvailability.canUseVoiceInput
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.unavailable,
    ),
    SecurityCapabilityStatus(
      title: 'Application PIN lock',
      description: lockState.config.pinEnabled
          ? 'Enabled with salted Argon2id hashing and failed-attempt throttling.'
          : 'Not enabled yet. Enable PIN lock below to protect app access.',
      state: lockState.config.pinEnabled
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.ready,
    ),
    SecurityCapabilityStatus(
      title: 'Biometric authentication',
      description: bioDescription,
      state: bioState,
    ),
    SecurityCapabilityStatus(
      title: 'Database encryption',
      description: encryption?.statusDescription ??
          'Checking active SQLCipher encryption status...',
      state: (encryption?.isDatabaseEncrypted ?? false)
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.unavailable,
    ),
    SecurityCapabilityStatus(
      title: 'Encrypted manual backup',
      description: backup.isImplemented
          ? 'Argon2id + AES-256-GCM authenticated `.dfbk` backup and restore.'
          : 'Not available in browser preview.',
      state: backup.isImplemented
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.unavailable,
    ),
  ];
});
