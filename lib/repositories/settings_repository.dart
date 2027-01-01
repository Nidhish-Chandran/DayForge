import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/app_theme_mode.dart';
import '../models/focus_models.dart';
import '../models/notification_models.dart';

/// Persistence layer for local application preferences stored in SQLite.
class SettingsRepository {
  SettingsRepository(this._database);

  static const String themePreferenceKey = 'theme_preference';
  static const String notificationsMasterKey = 'notifications_enabled';
  static const String habitRemindersKey = 'habit_reminders_enabled';
  static const String taskRemindersKey = 'task_reminders_enabled';
  static const String defaultTaskReminderMinutesKey =
      'default_task_reminder_minutes';
  static const String focusCompletionNotifKey =
      'focus_completion_notification_enabled';
  static const String hideNotificationContentKey =
      'notifications_hide_sensitive_content';
  static const String focusMinutesKey = 'focus_duration_minutes';
  static const String shortBreakMinutesKey = 'short_break_minutes';
  static const String longBreakMinutesKey = 'long_break_minutes';
  static const String sessionsBeforeLongBreakKey = 'sessions_before_long_break';

  final AppDatabase _database;

  Future<void> _put(String key, String value) {
    return _database.into(_database.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(
        key: key,
        value: value,
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Stream<Map<String, String>> _watchAll() {
    return _database.select(_database.appSettings).watch().map((rows) {
      return {for (final row in rows) row.key: row.value};
    });
  }

  Stream<AppThemePreference> watchThemePreference() {
    final query = _database.select(_database.appSettings)
      ..where((table) => table.key.equals(themePreferenceKey));
    return query.watchSingleOrNull().map(
      (row) => AppThemePreference.fromStorage(row?.value),
    );
  }

  Future<AppThemePreference> readThemePreference() async {
    final query = _database.select(_database.appSettings)
      ..where((table) => table.key.equals(themePreferenceKey));
    final row = await query.getSingleOrNull();
    return AppThemePreference.fromStorage(row?.value);
  }

  Future<void> saveThemePreference(AppThemePreference preference) {
    return _put(themePreferenceKey, preference.storageValue);
  }

  NotificationPreferences _parseNotificationPrefs(Map<String, String> map) {
    return NotificationPreferences(
      masterEnabled: map[notificationsMasterKey] != 'false',
      habitRemindersEnabled: map[habitRemindersKey] != 'false',
      taskRemindersEnabled: map[taskRemindersKey] != 'false',
      defaultTaskReminderMinutes:
          int.tryParse(map[defaultTaskReminderMinutesKey] ?? '') ?? 30,
      focusCompletionNotificationEnabled:
          map[focusCompletionNotifKey] != 'false',
      hideSensitiveContent: map[hideNotificationContentKey] == 'true',
    );
  }

  Stream<NotificationPreferences> watchNotificationPreferences() {
    return _watchAll().map(_parseNotificationPrefs);
  }

  Future<NotificationPreferences> readNotificationPreferences() async {
    final rows = await _database.select(_database.appSettings).get();
    return _parseNotificationPrefs({for (final row in rows) row.key: row.value});
  }

  Future<void> saveNotificationPreferences(
    NotificationPreferences preferences,
  ) async {
    await _database.transaction(() async {
      await _put(notificationsMasterKey, '${preferences.masterEnabled}');
      await _put(habitRemindersKey, '${preferences.habitRemindersEnabled}');
      await _put(taskRemindersKey, '${preferences.taskRemindersEnabled}');
      await _put(
        defaultTaskReminderMinutesKey,
        '${preferences.defaultTaskReminderMinutes}',
      );
      await _put(
        focusCompletionNotifKey,
        '${preferences.focusCompletionNotificationEnabled}',
      );
      await _put(
        hideNotificationContentKey,
        '${preferences.hideSensitiveContent}',
      );
    });
  }

  FocusTimerPreferences _parseFocusPrefs(Map<String, String> map) {
    return FocusTimerPreferences(
      focusMinutes: (int.tryParse(map[focusMinutesKey] ?? '') ?? 25).clamp(1, 180),
      shortBreakMinutes:
          (int.tryParse(map[shortBreakMinutesKey] ?? '') ?? 5).clamp(1, 60),
      longBreakMinutes:
          (int.tryParse(map[longBreakMinutesKey] ?? '') ?? 15).clamp(1, 90),
      sessionsBeforeLongBreak:
          (int.tryParse(map[sessionsBeforeLongBreakKey] ?? '') ?? 4).clamp(1, 12),
    );
  }

  Stream<FocusTimerPreferences> watchFocusTimerPreferences() {
    return _watchAll().map(_parseFocusPrefs);
  }

  Future<FocusTimerPreferences> readFocusTimerPreferences() async {
    final rows = await _database.select(_database.appSettings).get();
    return _parseFocusPrefs({for (final row in rows) row.key: row.value});
  }

  Future<void> saveFocusTimerPreferences(
    FocusTimerPreferences preferences,
  ) async {
    await _database.transaction(() async {
      await _put(focusMinutesKey, '${preferences.focusMinutes}');
      await _put(shortBreakMinutesKey, '${preferences.shortBreakMinutes}');
      await _put(longBreakMinutesKey, '${preferences.longBreakMinutes}');
      await _put(
        sessionsBeforeLongBreakKey,
        '${preferences.sessionsBeforeLongBreak}',
      );
    });
  }
}
