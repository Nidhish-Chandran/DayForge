import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/security_provider.dart';

/// Dedicated lock screen rendered exclusively when DayForge is locked.
///
/// Protected app screens are NOT mounted underneath this widget.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _pinController = TextEditingController();
  String? _errorMessage;
  bool _busy = false;
  bool _triedAutoBiometric = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final lockState = ref.read(appLockControllerProvider);
      if (lockState.config.biometricsEnabled && !_triedAutoBiometric) {
        _triedAutoBiometric = true;
        _authenticateBiometrics();
      }
    });
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submitPin() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });

    final result =
        await ref.read(appLockControllerProvider.notifier).unlockWithPin(pin);
    if (!mounted) return;
    if (!result.success) {
      _pinController.clear();
      setState(() {
        _busy = false;
        _errorMessage = result.message ?? 'Incorrect PIN.';
      });
    }
  }

  Future<void> _authenticateBiometrics() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });

    final ok = await ref
        .read(appLockControllerProvider.notifier)
        .unlockWithBiometrics();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _errorMessage = 'Biometric unlock cancelled or failed. Use your PIN.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 36,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('DayForge Locked', style: textTheme.headlineSmall),
                    const SizedBox(height: 6),
                    Text(
                      'Enter your PIN to access your habits, tasks, and insights.',
                      style: textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    if (lockState.biometricNotice != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        color: scheme.surfaceContainerHigh,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            lockState.biometricNotice!,
                            style: textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: _pinController,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      keyboardType: TextInputType.number,
                      maxLength: 8,
                      textAlign: TextAlign.center,
                      onSubmitted: (_) => _submitPin(),
                      decoration: InputDecoration(
                        labelText: 'PIN',
                        errorText: _errorMessage,
                        border: const OutlineInputBorder(),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _submitPin,
                        child: Text(_busy ? 'Verifying...' : 'Unlock'),
                      ),
                    ),
                    if (lockState.config.biometricsEnabled) ...[
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: _busy ? null : _authenticateBiometrics,
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: const Text('Unlock with biometrics'),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Forgot PIN? DayForge has no insecure reset bypass. '
                      'Clearing app data resets access; you can then restore '
                      'from an encrypted backup.',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
