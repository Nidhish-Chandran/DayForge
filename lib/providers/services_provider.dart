import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/security_status.dart';
import '../services/notification_service.dart';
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
  final backup = ref.watch(backupServiceProvider);

  return [
    const SecurityCapabilityStatus(
      title: 'Offline local storage',
      description:
          'All data stays on-device. No accounts, remote APIs, or cloud sync.',
      state: SecurityCapabilityState.active,
    ),
    SecurityCapabilityStatus(
      title: 'Application PIN lock',
      description: lockState.config.pinEnabled
          ? 'Enabled with salted Argon2id hashing and failed-attempt throttling.'
          : 'Not configured yet. Enable PIN lock below to protect app access.',
      state: lockState.config.pinEnabled
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.ready,
    ),
    SecurityCapabilityStatus(
      title: 'Biometric authentication',
      description: lockState.config.biometricsEnabled
          ? 'Enabled via Android local_auth with PIN fallback.'
          : 'Available after enabling PIN protection on supported Android devices.',
      state: lockState.config.biometricsEnabled
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.ready,
    ),
    SecurityCapabilityStatus(
      title: 'Database encryption',
      description: encryption?.statusDescription ??
          'Checking active SQLCipher encryption status...',
      state: (encryption?.isDatabaseEncrypted ?? false)
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.planned,
    ),
    SecurityCapabilityStatus(
      title: 'Encrypted manual backup',
      description: backup.isImplemented
          ? 'Argon2id + AES-256-GCM authenticated `.dfbk` backup and restore.'
          : 'Not available in browser preview.',
      state: backup.isImplemented
          ? SecurityCapabilityState.active
          : SecurityCapabilityState.planned,
    ),
  ];
});
