import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/security_provider.dart';
import '../screens/lock_screen.dart';
import '../theme/app_theme.dart';

/// Lifecycle-aware security gate wrapping protected application content.
///
/// When locked, protected screens are unmounted completely so no sensitive data
/// can be exposed or navigated to before authentication.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(appLockControllerProvider.notifier);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      controller.onAppBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      controller.onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockControllerProvider);
    // Fail closed: never mount protected screens while security state is still
    // loading asynchronously from secure storage.
    if (!lockState.isInitialized) {
      return const _SecurityBootstrapView();
    }
    if (lockState.isLocked) {
      return const LockScreen();
    }
    return widget.child;
  }
}

/// Splash-matched screen rendered strictly while PIN/lock state loads.
/// Contains zero user data and prevents any brief flash of protected screens.
class _SecurityBootstrapView extends StatelessWidget {
  const _SecurityBootstrapView();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.darkBackground,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/branding/dayforge_splash_logo.png',
                  width: 84,
                  height: 84,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                const SizedBox(height: AppSpacing.lg),
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.forgeAmber,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
