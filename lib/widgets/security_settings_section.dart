import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/security_models.dart';
import '../providers/security_provider.dart';
import '../services/pin_service.dart';
import 'section_header.dart';

/// Complete Security & Backup Settings section (App Lock PIN, Biometrics,
/// Auto-lock timeout, live SQLCipher status, and Encrypted Manual Backup).
class SecuritySettingsSection extends ConsumerWidget {
  const SecuritySettingsSection({super.key});

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _setupPinDialog(BuildContext context, WidgetRef ref) async {
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;

    final pin = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Enable PIN lock'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose a 4–8 digit PIN. DayForge hashes it with Argon2id and '
                'offers no insecure reset bypass — keep an encrypted backup.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: PinService.maxPinLength,
                decoration: const InputDecoration(
                  labelText: 'New PIN',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: PinService.maxPinLength,
                decoration: InputDecoration(
                  labelText: 'Confirm PIN',
                  errorText: errorText,
                  border: const OutlineInputBorder(),
                  counterText: '',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final first = pinCtrl.text.trim();
                final confirm = confirmCtrl.text.trim();
                final formatError =
                    ref.read(pinServiceProvider).validatePinFormat(first);
                if (formatError != null) {
                  setState(() => errorText = formatError);
                  return;
                }
                if (first != confirm) {
                  setState(() => errorText = 'PIN entries do not match.');
                  return;
                }
                Navigator.of(context).pop(first);
              },
              child: const Text('Enable'),
            ),
          ],
        ),
      ),
    );

    pinCtrl.dispose();
    confirmCtrl.dispose();
    if (pin == null || !context.mounted) return;

    try {
      await ref.read(appLockControllerProvider.notifier).enablePin(pin);
      if (context.mounted) _showSnack(context, 'PIN lock enabled.');
    } catch (error) {
      if (context.mounted) _showSnack(context, error.toString());
    }
  }

  Future<void> _changePinDialog(BuildContext context, WidgetRef ref) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Change PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: PinService.maxPinLength,
                decoration: const InputDecoration(
                  labelText: 'Current PIN',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: PinService.maxPinLength,
                decoration: const InputDecoration(
                  labelText: 'New PIN',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: PinService.maxPinLength,
                decoration: InputDecoration(
                  labelText: 'Confirm new PIN',
                  errorText: errorText,
                  border: const OutlineInputBorder(),
                  counterText: '',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final formatError = ref
                    .read(pinServiceProvider)
                    .validatePinFormat(newCtrl.text.trim());
                if (formatError != null) {
                  setState(() => errorText = formatError);
                  return;
                }
                if (newCtrl.text.trim() != confirmCtrl.text.trim()) {
                  setState(() => errorText = 'New PIN entries do not match.');
                  return;
                }
                Navigator.of(context).pop(true);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );

    final currentPin = currentCtrl.text.trim();
    final newPin = newCtrl.text.trim();
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
    if (confirmed != true || !context.mounted) return;

    final result = await ref
        .read(appLockControllerProvider.notifier)
        .changePin(currentPin: currentPin, newPin: newPin);
    if (!context.mounted) return;
    _showSnack(
      context,
      result.success ? 'PIN updated.' : (result.message ?? 'PIN update failed.'),
    );
  }

  Future<void> _disablePinDialog(BuildContext context, WidgetRef ref) async {
    final currentCtrl = TextEditingController();
    final currentPin = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disable PIN lock'),
        content: TextField(
          controller: currentCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: PinService.maxPinLength,
          decoration: const InputDecoration(
            labelText: 'Current PIN',
            border: OutlineInputBorder(),
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(currentCtrl.text.trim()),
            child: const Text('Disable'),
          ),
        ],
      ),
    );
    currentCtrl.dispose();
    if (currentPin == null || currentPin.isEmpty || !context.mounted) return;

    final result = await ref
        .read(appLockControllerProvider.notifier)
        .disablePin(currentPin);
    if (!context.mounted) return;
    _showSnack(
      context,
      result.success
          ? 'PIN lock and biometric unlock disabled.'
          : (result.message ?? 'Incorrect PIN.'),
    );
  }

  Future<String?> _promptPasswordDialog({
    required BuildContext context,
    required String title,
    required String helper,
    bool confirm = false,
  }) async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;

    final password = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(helper),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Backup password',
                  border: OutlineInputBorder(),
                ),
              ),
              if (confirm) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Confirm password',
                    errorText: errorText,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final pass = passCtrl.text;
                if (pass.length < 6) {
                  setState(
                    () => errorText = 'Password must be at least 6 characters.',
                  );
                  return;
                }
                if (confirm && pass != confirmCtrl.text) {
                  setState(() => errorText = 'Passwords do not match.');
                  return;
                }
                Navigator.of(context).pop(pass);
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    passCtrl.dispose();
    confirmCtrl.dispose();
    return password;
  }

  Future<void> _handleCreateBackup(BuildContext context, WidgetRef ref) async {
    final password = await _promptPasswordDialog(
      context: context,
      title: 'Create encrypted backup',
      helper:
          'Enter a strong password to encrypt your backup with Argon2id and '
          'AES-256-GCM. Passwords are never stored.',
      confirm: true,
    );
    if (password == null || !context.mounted) return;

    try {
      final saved = await ref
          .read(appLockControllerProvider.notifier)
          .createEncryptedBackup(password: password);
      if (!context.mounted) return;
      _showSnack(
        context,
        saved == null ? 'Backup cancelled.' : 'Encrypted backup saved.',
      );
    } catch (error) {
      if (context.mounted) _showSnack(context, 'Backup failed: $error');
    }
  }

  Future<void> _handleRestoreBackup(BuildContext context, WidgetRef ref) async {
    try {
      final bytes = await ref
          .read(appLockControllerProvider.notifier)
          .pickBackupFileBytes();
      if (bytes == null || !context.mounted) return;

      final password = await _promptPasswordDialog(
        context: context,
        title: 'Restore encrypted backup',
        helper: 'Enter the password used when this backup was created.',
      );
      if (password == null || !context.mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace current database?'),
          content: const Text(
            'Restoring replaces your current habits, tasks, insights, and focus '
            'sessions with the backup after verifying integrity. A safety copy '
            'is kept until verification succeeds.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;

      final metadata = await ref
          .read(appLockControllerProvider.notifier)
          .restoreEncryptedBackup(backupBytes: bytes, password: password);
      if (context.mounted) {
        _showSnack(
          context,
          'Backup restored (schema v${metadata.schemaVersion}).',
        );
      }
    } catch (error) {
      if (context.mounted) _showSnack(context, 'Restore failed: $error');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lockState = ref.watch(appLockControllerProvider);
    final bioAvailability = ref.watch(biometricAvailabilityProvider).value;
    final encryption = ref.watch(databaseEncryptionStatusProvider).value;
    final backupService = ref.watch(backupServiceProvider);
    final config = lockState.config;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'App Lock & Biometrics'),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.pin_outlined),
                title: Text(
                  config.pinEnabled ? 'PIN lock enabled' : 'PIN lock disabled',
                ),
                subtitle: Text(
                  config.pinEnabled
                      ? 'Argon2id hashed verifier with failed-attempt lockout.'
                      : 'Protect DayForge with a 4–8 digit PIN.',
                ),
                trailing: config.pinEnabled
                    ? PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'change') _changePinDialog(context, ref);
                          if (action == 'disable') _disablePinDialog(context, ref);
                          if (action == 'lock') {
                            ref
                                .read(appLockControllerProvider.notifier)
                                .lockNow();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'lock',
                            child: Text('Lock now'),
                          ),
                          PopupMenuItem(
                            value: 'change',
                            child: Text('Change PIN'),
                          ),
                          PopupMenuItem(
                            value: 'disable',
                            child: Text('Disable PIN'),
                          ),
                        ],
                      )
                    : FilledButton.tonal(
                        onPressed: () => _setupPinDialog(context, ref),
                        child: const Text('Enable'),
                      ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.all(14),
                child: DropdownButtonFormField<AutoLockTimeout>(
                  initialValue: config.autoLockTimeout,
                  decoration: const InputDecoration(
                    labelText: 'Auto-lock after backgrounding',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final option in AutoLockTimeout.values)
                      DropdownMenuItem(
                        value: option,
                        child: Text(option.label),
                      ),
                  ],
                  onChanged: config.pinEnabled
                      ? (value) {
                          if (value != null) {
                            ref
                                .read(appLockControllerProvider.notifier)
                                .setAutoLockTimeout(value);
                          }
                        }
                      : null,
                ),
              ),
              const Divider(),
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint_rounded),
                title: const Text('Biometric unlock'),
                subtitle: Text(
                  !config.pinEnabled
                      ? 'Enable PIN protection first.'
                      : bioAvailability == null
                      ? 'Checking device biometric support...'
                      : bioAvailability.isAvailable
                      ? 'Enrolled: ${bioAvailability.enrolledBiometrics.map((e) => e.name).join(', ')}'
                      : 'Unavailable or not enrolled on this device.',
                ),
                value: config.biometricsEnabled,
                onChanged: config.pinEnabled &&
                        (bioAvailability?.isAvailable ?? false)
                    ? (enabled) async {
                        try {
                          await ref
                              .read(appLockControllerProvider.notifier)
                              .setBiometricsEnabled(enabled);
                        } catch (error) {
                          if (context.mounted) {
                            _showSnack(context, error.toString());
                          }
                        }
                      }
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader(title: 'Database Security & Encrypted Backup'),
        const SizedBox(height: 10),
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: Icon(
                  (encryption?.isDatabaseEncrypted ?? false)
                      ? Icons.enhanced_encryption_rounded
                      : Icons.no_encryption_gmailerrorred_outlined,
                ),
                title: Text(
                  (encryption?.isDatabaseEncrypted ?? false)
                      ? 'Database encrypted (SQLCipher ${encryption!.cipherVersion})'
                      : 'Database not encrypted on this runtime',
                ),
                subtitle: Text(
                  encryption?.statusDescription ?? 'Checking SQLCipher...',
                  style: textTheme.bodySmall,
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      config.lastBackupAt != null
                          ? 'Last encrypted backup: '
                                '${DateFormatting.formatShortDate(config.lastBackupAt!)}'
                          : 'No encrypted backup created yet.',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: backupService.isImplemented
                              ? () => _handleCreateBackup(context, ref)
                              : null,
                          icon: const Icon(Icons.backup_outlined, size: 18),
                          label: const Text('Create backup'),
                        ),
                        OutlinedButton.icon(
                          onPressed: backupService.isImplemented
                              ? () => _handleRestoreBackup(context, ref)
                              : null,
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: const Text('Restore backup'),
                        ),
                      ],
                    ),
                    if (!backupService.isImplemented) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Encrypted SQLite backup is disabled in browser preview.',
                        style: textTheme.labelSmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
