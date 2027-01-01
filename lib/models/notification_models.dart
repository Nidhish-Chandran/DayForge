/// Persistent notification preferences stored in `app_settings`.
class NotificationPreferences {
  const NotificationPreferences({
    this.masterEnabled = true,
    this.habitRemindersEnabled = true,
    this.taskRemindersEnabled = true,
    this.defaultTaskReminderMinutes = 30,
    this.focusCompletionNotificationEnabled = true,
    this.hideSensitiveContent = false,
  });

  final bool masterEnabled;
  final bool habitRemindersEnabled;
  final bool taskRemindersEnabled;

  /// Minutes before a task deadline (`0` = at deadline, `-1` = disabled).
  final int defaultTaskReminderMinutes;
  final bool focusCompletionNotificationEnabled;

  /// When `true`, scheduled alerts use generic titles and bodies so habit and
  /// task names are not written to Android's plaintext
  /// `scheduled_notifications.xml` cache or displayed on lock screens.
  final bool hideSensitiveContent;

  static const defaults = NotificationPreferences();

  NotificationPreferences copyWith({
    bool? masterEnabled,
    bool? habitRemindersEnabled,
    bool? taskRemindersEnabled,
    int? defaultTaskReminderMinutes,
    bool? focusCompletionNotificationEnabled,
    bool? hideSensitiveContent,
  }) {
    return NotificationPreferences(
      masterEnabled: masterEnabled ?? this.masterEnabled,
      habitRemindersEnabled:
          habitRemindersEnabled ?? this.habitRemindersEnabled,
      taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
      defaultTaskReminderMinutes:
          defaultTaskReminderMinutes ?? this.defaultTaskReminderMinutes,
      focusCompletionNotificationEnabled:
          focusCompletionNotificationEnabled ??
          this.focusCompletionNotificationEnabled,
      hideSensitiveContent: hideSensitiveContent ?? this.hideSensitiveContent,
    );
  }
}

/// Supported timing presets for task deadline reminders.
abstract final class TaskReminderTiming {
  static const int useDefault = -999; // UI sentinel only
  static const int disabled = -1;
  static const int atDeadline = 0;
  static const int min15 = 15;
  static const int min30 = 30;
  static const int hour1 = 60;
  static const int day1 = 1440;

  static const List<int> defaultChoices = [
    disabled,
    atDeadline,
    min15,
    min30,
    hour1,
    day1,
  ];

  static String labelFor(int? minutes) {
    if (minutes == null) return 'Use default';
    return switch (minutes) {
      disabled => 'Off',
      atDeadline => 'At deadline',
      min15 => '15 min before',
      min30 => '30 min before',
      hour1 => '1 hour before',
      day1 => '1 day before',
      _ => '$minutes min before',
    };
  }
}

/// Explicit permission state returned by the notification backend.
enum NotificationPermissionState {
  granted(label: 'Granted'),
  denied(label: 'Denied'),
  unavailable(label: 'Unavailable on this platform');

  const NotificationPermissionState({required this.label});

  final String label;
}

/// Pure representation of a scheduled local notification for idempotent
/// reconciliation and unit testing.
class ScheduledNotificationSpec {
  const ScheduledNotificationSpec({
    required this.id,
    required this.channelId,
    required this.title,
    required this.body,
    required this.scheduledAt,
    this.payload,
  });

  final int id;
  final String channelId;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final String? payload;
}

/// Deterministic, collision-free notification ID generators.
abstract final class NotificationIds {
  static const String habitChannelId = 'dayforge_habits';
  static const String taskChannelId = 'dayforge_tasks';
  static const String focusChannelId = 'dayforge_focus';
  static const String testChannelId = 'dayforge_test';

  static const int focusCompletionId = 3000001;
  static const int testNotificationId = 3000099;

  /// Stable ID for a habit reminder on a given calendar day (rolling window).
  static int forHabitDate(int habitId, DateTime date) {
    final epochDay = DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(2025, 1, 1))
        .inDays;
    final slot = epochDay.abs() % 100;
    return 100000 + ((habitId % 18000) * 100) + slot;
  }

  /// Stable ID for a single task deadline notification.
  static int forTask(int taskId) => 2000000 + (taskId % 900000);
}
