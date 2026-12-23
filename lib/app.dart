import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation/app_shell.dart';
import 'providers/notification_providers.dart';
import 'providers/settings_provider.dart';
import 'theme/app_theme.dart';
import 'widgets/app_lock_gate.dart';

/// Root Material 3 application widget for DayForge.
class DayForgeApp extends ConsumerStatefulWidget {
  const DayForgeApp({super.key});

  @override
  ConsumerState<DayForgeApp> createState() => _DayForgeAppState();
}

class _DayForgeAppState extends ConsumerState<DayForgeApp> {
  @override
  void initState() {
    super.initState();
    // Reconcile pending local reminders safely on startup.
    Future.microtask(() async {
      try {
        await ref.read(notificationControllerProvider).reconcileAll();
      } catch (_) {
        // Non-fatal on platforms without notification plugins (e.g. web/tests).
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final themePreference = ref.watch(themePreferenceProvider);

    return MaterialApp(
      title: 'DayForge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themePreference.themeMode,
      home: const AppLockGate(child: AppShell()),
    );
  }
}
