import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/notification_models.dart';

/// Platform abstraction for local notifications so scheduling and reconciliation
/// are fully unit-testable with mocked/in-memory backends.
abstract interface class NotificationBackend {
  Future<bool> initialize();
  Future<NotificationPermissionState> checkPermission();
  Future<NotificationPermissionState> requestPermission();
  Future<List<int>> getPendingIds();
  Future<void> schedule(ScheduledNotificationSpec spec);
  Future<void> showNow({
    required int id,
    required String channelId,
    required String title,
    required String body,
    String? payload,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

/// Real Android/local implementation wrapping `flutter_local_notifications` v23.
///
/// NOTE: On Android, Doze mode, battery optimization, and inexact alarms
/// (`inexactAllowWhileIdle`) may delay or suppress notification delivery.
class NotificationService implements NotificationBackend {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _timezonesInitialized = false;

  bool get isInitialized => _initialized;

  void _ensureTimezones() {
    if (_timezonesInitialized) return;
    tz_data.initializeTimeZones();
    _timezonesInitialized = true;
  }

  NotificationDetails _detailsFor(String channelId) {
    final (channelName, description) = switch (channelId) {
      NotificationIds.habitChannelId => (
        'Habit Reminders',
        'Scheduled reminders for recurring DayForge habits.',
      ),
      NotificationIds.taskChannelId => (
        'Task Deadlines',
        'Reminders before one-time task deadlines.',
      ),
      NotificationIds.focusChannelId => (
        'Focus Timer',
        'Alerts when a focus or break session completes.',
      ),
      _ => ('General Notifications', 'DayForge test and general alerts.'),
    };

    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: description,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
    );
  }

  @override
  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      _ensureTimezones();
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const settings = InitializationSettings(android: androidSettings);
      final result = await _plugin.initialize(settings: settings);
      _initialized = result ?? false;
      return _initialized;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<NotificationPermissionState> checkPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return NotificationPermissionState.unavailable;
    }
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await android?.areNotificationsEnabled();
      if (enabled == true) {
        return NotificationPermissionState.granted;
      }
      return NotificationPermissionState.denied;
    } on MissingPluginException {
      return NotificationPermissionState.unavailable;
    } on PlatformException {
      return NotificationPermissionState.unavailable;
    }
  }

  @override
  Future<NotificationPermissionState> requestPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return NotificationPermissionState.unavailable;
    }
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      if (granted == true) {
        return NotificationPermissionState.granted;
      }
      return await checkPermission();
    } on MissingPluginException {
      return NotificationPermissionState.unavailable;
    } on PlatformException {
      return NotificationPermissionState.unavailable;
    }
  }

  @override
  Future<List<int>> getPendingIds() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending.map((req) => req.id).toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<void> schedule(ScheduledNotificationSpec spec) async {
    try {
      await initialize();
      _ensureTimezones();
      final tzScheduled = tz.TZDateTime.from(spec.scheduledAt.toUtc(), tz.UTC);
      await _plugin.zonedSchedule(
        id: spec.id,
        title: spec.title,
        body: spec.body,
        scheduledDate: tzScheduled,
        notificationDetails: _detailsFor(spec.channelId),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: spec.payload,
      );
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  @override
  Future<void> showNow({
    required int id,
    required String channelId,
    required String title,
    required String body,
    String? payload,
  }) async {
    try {
      await initialize();
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _detailsFor(channelId),
        payload: payload,
      );
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  @override
  Future<void> cancel(int id) async {
    try {
      await _plugin.cancel(id: id);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
