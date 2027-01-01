import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/security_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/inline_banner.dart';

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
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      child: Image.asset(
                        'assets/branding/dayforge_icon.png',
                        width: 68,
                        height: 68,
                        errorBuilder: (_, _, _) => Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: AppIconSizes.hero,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('DayForge Locked', style: textTheme.headlineSmall),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Enter your PIN to access your habits, tasks, and insights.',
                      style: textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    if (lockState.biometricNotice != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      InlineBanner(
                        message: lockState.biometricNotice!,
                        tone: InlineBannerTone.info,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    TextField(
                      controller: _pinController,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      keyboardType: TextInputType.number,
                      maxLength: 8,
                      textAlign: TextAlign.center,
                      onSubmitted: (_) => _submitPin(),
                      style: textTheme.titleLarge?.copyWith(
                        letterSpacing: 6,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: InputDecoration(
                        labelText: 'PIN',
                        errorText: _errorMessage,
                        counterText: '',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _submitPin,
                        child: Text(_busy ? 'Verifying...' : 'Unlock'),
                      ),
                    ),
                    if (lockState.config.biometricsEnabled) ...[
                      const SizedBox(height: AppSpacing.sm),
                      TextButton.icon(
                        onPressed: _busy ? null : _authenticateBiometrics,
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: const Text('Unlock with biometrics'),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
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
