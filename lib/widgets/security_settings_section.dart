import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/security_models.dart';
import '../providers/database_provider.dart';
import '../providers/notification_providers.dart';
import '../providers/security_provider.dart';
import '../services/pin_service.dart';
import '../theme/app_theme.dart';
import 'grouped_card.dart';
import 'section_header.dart';

/// Complete Security & Backup Settings section (App Lock PIN, Biometrics,
/// Auto-lock timeout, live SQLCipher status, and Encrypted Manual Backup).
class SecuritySettingsSection extends ConsumerWidget {
  const SecuritySettingsSection({super.key});

  void _showSnack(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _setupPinDialog(BuildContext context, WidgetRef ref) async {
    final pinService = ref.read(pinServiceProvider);
    final lockNotifier = ref.read(appLockControllerProvider.notifier);
    final settingsRepo = ref.read(settingsRepositoryProvider);
    final notificationController = ref.read(notificationControllerProvider);

    final pin = await showDialog<String>(
      context: context,
      builder: (_) => _SetupPinDialog(pinService: pinService),
    );
    if (pin == null || !context.mounted) return;

    try {
      await lockNotifier.enablePin(pin);
      // Automatically switch scheduled notifications to generic privacy-safe
      // text so habit/task titles are not stored in plaintext notification XML.
      final currentNotifPrefs = await settingsRepo.readNotificationPreferences();
      if (!currentNotifPrefs.hideSensitiveContent) {
        await notificationController.savePreferences(
          currentNotifPrefs.copyWith(hideSensitiveContent: true),
        );
      }
      if (context.mounted) {
        _showSnack(
          context,
          'PIN lock enabled. Notification content is now hidden by default.',
        );
      }
    } catch (error) {
      if (context.mounted) _showSnack(context, error.toString());
    }
  }

  Future<void> _changePinDialog(BuildContext context, WidgetRef ref) async {
    final pinService = ref.read(pinServiceProvider);
    final lockNotifier = ref.read(appLockControllerProvider.notifier);

    final submission = await showDialog<({String currentPin, String newPin})>(
      context: context,
      builder: (_) => _ChangePinDialog(pinService: pinService),
    );
    if (submission == null || !context.mounted) return;

    final result = await lockNotifier.changePin(
      currentPin: submission.currentPin,
      newPin: submission.newPin,
    );
    if (!context.mounted) return;
    _showSnack(
      context,
      result.success ? 'PIN updated.' : (result.message ?? 'PIN update failed.'),
    );
  }

  Future<void> _disablePinDialog(BuildContext context, WidgetRef ref) async {
    final lockNotifier = ref.read(appLockControllerProvider.notifier);

    final currentPin = await showDialog<String>(
      context: context,
      builder: (_) => const _DisablePinDialog(),
    );
    if (currentPin == null || currentPin.isEmpty || !context.mounted) return;

    final result = await lockNotifier.disablePin(currentPin);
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
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _BackupPasswordDialog(
        title: title,
        helper: helper,
        confirm: confirm,
      ),
    );
  }

  Future<void> _handleCreateBackup(BuildContext context, WidgetRef ref) async {
    final lockNotifier = ref.read(appLockControllerProvider.notifier);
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
      final saved = await lockNotifier.createEncryptedBackup(password: password);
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
    final lockNotifier = ref.read(appLockControllerProvider.notifier);
    final notificationController = ref.read(notificationControllerProvider);
    try {
      final bytes = await lockNotifier.pickBackupFileBytes();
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

      final metadata = await lockNotifier.restoreEncryptedBackup(
        backupBytes: bytes,
        password: password,
      );
      try {
        await notificationController.reconcileAll();
      } catch (_) {
        // Best-effort notification reconciliation after restore.
      }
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
    final semantic = context.semanticColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'App Lock & Biometrics'),
        const SizedBox(height: AppSpacing.xs),
        GroupedCard(
          children: [
            ListTile(
              leading: Icon(
                Icons.pin_outlined,
                color: config.pinEnabled ? semantic.success : null,
              ),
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
            Padding(
              padding: AppSpacing.cardPadding,
              child: DropdownButtonFormField<AutoLockTimeout>(
                isExpanded: true,
                initialValue: config.autoLockTimeout,
                decoration: const InputDecoration(
                  labelText: 'Auto-lock after backgrounding',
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
        const SizedBox(height: AppSpacing.xl),
        const SectionHeader(title: 'Database Security & Encrypted Backup'),
        const SizedBox(height: AppSpacing.xs),
        GroupedCard(
          children: [
            ListTile(
              leading: Icon(
                (encryption?.isDatabaseEncrypted ?? false)
                    ? Icons.enhanced_encryption_rounded
                    : Icons.no_encryption_gmailerrorred_outlined,
                color: (encryption?.isDatabaseEncrypted ?? false)
                    ? semantic.success
                    : semantic.warning,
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
            Padding(
              padding: AppSpacing.cardPadding,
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
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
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
                    const SizedBox(height: AppSpacing.xxs),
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
      ],
    );
  }
}

class _SetupPinDialog extends StatefulWidget {
  const _SetupPinDialog({required this.pinService});

  final PinService pinService;

  @override
  State<_SetupPinDialog> createState() => _SetupPinDialogState();
}

class _SetupPinDialogState extends State<_SetupPinDialog> {
  final _pinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final first = _pinCtrl.text.trim();
    final confirm = _confirmCtrl.text.trim();
    final formatError = widget.pinService.validatePinFormat(first);
    if (formatError != null) {
      setState(() => _errorText = formatError);
      return;
    }
    if (first != confirm) {
      setState(() => _errorText = 'PIN entries do not match.');
      return;
    }
    Navigator.of(context).pop(first);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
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
            controller: _pinCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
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
            controller: _confirmCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            keyboardType: TextInputType.number,
            maxLength: PinService.maxPinLength,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Confirm PIN',
              errorText: _errorText,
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
          onPressed: _submit,
          child: const Text('Enable'),
        ),
      ],
    );
  }
}

class _ChangePinDialog extends StatefulWidget {
  const _ChangePinDialog({required this.pinService});

  final PinService pinService;

  @override
  State<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<_ChangePinDialog> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final currentPin = _currentCtrl.text.trim();
    final newPin = _newCtrl.text.trim();
    final confirmPin = _confirmCtrl.text.trim();
    final formatError = widget.pinService.validatePinFormat(newPin);
    if (formatError != null) {
      setState(() => _errorText = formatError);
      return;
    }
    if (newPin != confirmPin) {
      setState(() => _errorText = 'New PIN entries do not match.');
      return;
    }
    Navigator.of(context).pop((currentPin: currentPin, newPin: newPin));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _currentCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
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
            controller: _newCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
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
            controller: _confirmCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            keyboardType: TextInputType.number,
            maxLength: PinService.maxPinLength,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Confirm new PIN',
              errorText: _errorText,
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
          onPressed: _submit,
          child: const Text('Update'),
        ),
      ],
    );
  }
}

class _DisablePinDialog extends StatefulWidget {
  const _DisablePinDialog();

  @override
  State<_DisablePinDialog> createState() => _DisablePinDialogState();
}

class _DisablePinDialogState extends State<_DisablePinDialog> {
  final _currentCtrl = TextEditingController();

  @override
  void dispose() {
    _currentCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_currentCtrl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Disable PIN lock'),
      content: TextField(
        controller: _currentCtrl,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: TextInputType.number,
        maxLength: PinService.maxPinLength,
        onSubmitted: (_) => _submit(),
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
          onPressed: _submit,
          child: const Text('Disable'),
        ),
      ],
    );
  }
}

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({
    required this.title,
    required this.helper,
    required this.confirm,
  });

  final String title;
  final String helper;
  final bool confirm;

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final pass = _passCtrl.text;
    if (pass.length < 6) {
      setState(() => _errorText = 'Password must be at least 6 characters.');
      return;
    }
    if (widget.confirm && pass != _confirmCtrl.text) {
      setState(() => _errorText = 'Passwords do not match.');
      return;
    }
    Navigator.of(context).pop(pass);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.helper),
          const SizedBox(height: 12),
          TextField(
            controller: _passCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            onSubmitted: widget.confirm ? null : (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Backup password',
              border: OutlineInputBorder(),
            ),
          ),
          if (widget.confirm) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _confirmCtrl,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Confirm password',
                errorText: _errorText,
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
          onPressed: _submit,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
