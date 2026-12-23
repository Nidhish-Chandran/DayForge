import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_theme_mode.dart';
import 'database_provider.dart';

/// Manages the persisted light/dark/system theme preference.
class ThemePreferenceNotifier extends Notifier<AppThemePreference> {
  @override
  AppThemePreference build() {
    final repository = ref.watch(settingsRepositoryProvider);
    final subscription = repository.watchThemePreference().listen((preference) {
      if (state != preference) {
        state = preference;
      }
    });
    ref.onDispose(subscription.cancel);
    return AppThemePreference.dark;
  }

  Future<void> setPreference(AppThemePreference preference) async {
    state = preference;
    await ref.read(settingsRepositoryProvider).saveThemePreference(preference);
  }
}

final themePreferenceProvider =
    NotifierProvider<ThemePreferenceNotifier, AppThemePreference>(
      ThemePreferenceNotifier.new,
    );
