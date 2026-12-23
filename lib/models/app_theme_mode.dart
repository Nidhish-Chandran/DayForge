import 'package:material_ui/material_ui.dart';

/// Persisted user preference for application appearance.
enum AppThemePreference {
  system(storageValue: 'system', label: 'System', themeMode: ThemeMode.system),
  light(storageValue: 'light', label: 'Light', themeMode: ThemeMode.light),
  dark(storageValue: 'dark', label: 'Dark', themeMode: ThemeMode.dark);

  const AppThemePreference({
    required this.storageValue,
    required this.label,
    required this.themeMode,
  });

  final String storageValue;
  final String label;
  final ThemeMode themeMode;

  static AppThemePreference fromStorage(String? value) {
    for (final preference in AppThemePreference.values) {
      if (preference.storageValue == value) {
        return preference;
      }
    }
    return AppThemePreference.dark;
  }
}
