import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/focus_models.dart';
import '../models/notification_models.dart';
import '../repositories/focus_repository.dart';
import 'database_provider.dart';
import 'services_provider.dart';

/// Singleton provider for [FocusRepository] (overridable in web preview/tests).
final focusRepositoryProvider = Provider<FocusRepository>((ref) {
  return FocusRepository(ref.watch(appDatabaseProvider));
});

/// Customizable Pomodoro/focus duration preferences backed by `app_settings`.
final focusTimerPreferencesProvider =
    StreamProvider<FocusTimerPreferences>((ref) {
      return ref.watch(settingsRepositoryProvider).watchFocusTimerPreferences();
    });

/// Recent focus sessions list for the Focus Timer screen.
final recentFocusSessionsProvider =
    StreamProvider<List<FocusSessionRecord>>((ref) {
      return ref.watch(focusRepositoryProvider).watchRecentSessions(limit: 15);
    });

/// UI state of the active Focus Timer reconstructed from saved timestamps.
class FocusTimerState {
  const FocusTimerState({
    this.activeSession,
    this.selectedType = FocusSessionType.focus,
    this.customMinutes,
    this.linkedHabitId,
    this.linkedTaskId,
    this.completedFocusCycleCount = 0,
    required this.remainingSeconds,
    required this.plannedSeconds,
  });

  final FocusSessionRecord? activeSession;
  final FocusSessionType selectedType;
  final int? customMinutes;
  final int? linkedHabitId;
  final int? linkedTaskId;
  final int completedFocusCycleCount;
  final int remainingSeconds;
  final int plannedSeconds;

  bool get isRunning => activeSession?.status == FocusSessionStatus.running;
  bool get isPaused => activeSession?.status == FocusSessionStatus.paused;
  bool get hasActiveSession => activeSession != null;

  double get progress {
    if (plannedSeconds <= 0) return 0;
    return ((plannedSeconds - remainingSeconds) / plannedSeconds).clamp(0.0, 1.0);
  }

  String get formattedRemaining {
    final mins = (remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (remainingSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  FocusTimerState copyWith({
    FocusSessionRecord? activeSession,
    bool clearActiveSession = false,
    FocusSessionType? selectedType,
    int? customMinutes,
    bool clearCustomMinutes = false,
    int? linkedHabitId,
    bool clearLinkedHabit = false,
    int? linkedTaskId,
    bool clearLinkedTask = false,
    int? completedFocusCycleCount,
    int? remainingSeconds,
    int? plannedSeconds,
  }) {
    return FocusTimerState(
      activeSession:
          clearActiveSession ? null : (activeSession ?? this.activeSession),
      selectedType: selectedType ?? this.selectedType,
      customMinutes:
          clearCustomMinutes ? null : (customMinutes ?? this.customMinutes),
      linkedHabitId:
          clearLinkedHabit ? null : (linkedHabitId ?? this.linkedHabitId),
      linkedTaskId: clearLinkedTask ? null : (linkedTaskId ?? this.linkedTaskId),
      completedFocusCycleCount:
          completedFocusCycleCount ?? this.completedFocusCycleCount,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      plannedSeconds: plannedSeconds ?? this.plannedSeconds,
    );
  }
}

/// Manages Focus Timer lifecycle, wall-clock accuracy, recovery, and alerts.
class FocusTimerController extends Notifier<FocusTimerState> {
  Timer? _ticker;
  int _sessionCounter = 0;

  @override
  FocusTimerState build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _ticker = null;
    });

    final prefs = ref.watch(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    final defaultSeconds = prefs.durationSecondsFor(FocusSessionType.focus);

    return FocusTimerState(
      remainingSeconds: defaultSeconds,
      plannedSeconds: defaultSeconds,
    );
  }

  Future<void> recover({DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final repo = ref.read(focusRepositoryProvider);
    final prefs =
        await ref.read(settingsRepositoryProvider).readFocusTimerPreferences();
    if (!ref.mounted) return;
    final completedToday = await repo.countCompletedFocusSessionsToday(now);
    if (!ref.mounted) return;
    final recovered = await repo.recoverActiveSession(now: now);
    if (!ref.mounted) return;

    if (recovered == null || !recovered.status.isActive) {
      final nextType = recovered != null &&
              recovered.sessionType == FocusSessionType.focus &&
              recovered.status == FocusSessionStatus.completed
          ? _nextTypeAfterFocus(completedToday, prefs)
          : state.selectedType;
      final seconds = prefs.durationSecondsFor(nextType);
      state = state.copyWith(
        clearActiveSession: true,
        selectedType: nextType,
        completedFocusCycleCount: completedToday,
        plannedSeconds: seconds,
        remainingSeconds: seconds,
      );
      return;
    }

    state = state.copyWith(
      activeSession: recovered,
      selectedType: recovered.sessionType,
      linkedHabitId: recovered.linkedHabitId,
      linkedTaskId: recovered.linkedTaskId,
      completedFocusCycleCount: completedToday,
      plannedSeconds: recovered.plannedDurationSeconds,
      remainingSeconds: recovered.remainingSecondsAt(now),
    );
    if (recovered.status == FocusSessionStatus.running) {
      _startTicker();
    }
  }

  void selectSessionType(FocusSessionType type) {
    if (state.hasActiveSession) return;
    final prefs = ref.read(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    final seconds = prefs.durationSecondsFor(type);
    state = state.copyWith(
      selectedType: type,
      clearCustomMinutes: true,
      plannedSeconds: seconds,
      remainingSeconds: seconds,
    );
  }

  void setCustomDurationMinutes(int minutes) {
    if (state.hasActiveSession || minutes <= 0) return;
    final seconds = minutes.clamp(1, 180) * 60;
    state = state.copyWith(
      selectedType: FocusSessionType.focus,
      customMinutes: minutes.clamp(1, 180),
      plannedSeconds: seconds,
      remainingSeconds: seconds,
    );
  }

  void setLinkedHabit(int? habitId) {
    if (habitId == null) {
      state = state.copyWith(clearLinkedHabit: true);
    } else {
      state = state.copyWith(linkedHabitId: habitId);
    }
  }

  void setLinkedTask(int? taskId) {
    if (taskId == null) {
      state = state.copyWith(clearLinkedTask: true);
    } else {
      state = state.copyWith(linkedTaskId: taskId);
    }
  }

  Future<void> savePreferences(FocusTimerPreferences preferences) async {
    await ref
        .read(settingsRepositoryProvider)
        .saveFocusTimerPreferences(preferences);
    if (!state.hasActiveSession && state.customMinutes == null) {
      final seconds = preferences.durationSecondsFor(state.selectedType);
      state = state.copyWith(
        plannedSeconds: seconds,
        remainingSeconds: seconds,
      );
    }
  }

  Future<void> start({DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final repo = ref.read(focusRepositoryProvider);
    final key = 'focus_${now.microsecondsSinceEpoch}_${_sessionCounter++}';

    final session = await repo.startSession(
      sessionKey: key,
      sessionType: state.selectedType,
      plannedDurationSeconds: state.plannedSeconds,
      now: now,
      linkedHabitId: state.linkedHabitId,
      linkedTaskId: state.linkedTaskId,
    );

    state = state.copyWith(
      activeSession: session,
      plannedSeconds: session.plannedDurationSeconds,
      remainingSeconds: session.remainingSecondsAt(now),
    );
    await _scheduleCompletionAlert(session, now);
    _startTicker();
  }

  Future<void> pause({DateTime? nowOverride}) async {
    final active = state.activeSession;
    if (active == null || active.status != FocusSessionStatus.running) return;
    _ticker?.cancel();
    final now = nowOverride ?? DateTime.now();
    final updated = await ref.read(focusRepositoryProvider).pauseSession(
      sessionId: active.id,
      now: now,
    );
    await ref
        .read(notificationServiceProvider)
        .cancel(NotificationIds.focusCompletionId);
    if (updated != null) {
      state = state.copyWith(
        activeSession: updated,
        remainingSeconds: updated.remainingSecondsAt(now),
      );
    }
  }

  Future<void> resume({DateTime? nowOverride}) async {
    final active = state.activeSession;
    if (active == null || active.status != FocusSessionStatus.paused) return;
    final now = nowOverride ?? DateTime.now();
    final updated = await ref.read(focusRepositoryProvider).resumeSession(
      sessionId: active.id,
      now: now,
    );
    if (updated != null) {
      state = state.copyWith(
        activeSession: updated,
        remainingSeconds: updated.remainingSecondsAt(now),
      );
      await _scheduleCompletionAlert(updated, now);
      _startTicker();
    }
  }

  Future<void> reset({DateTime? nowOverride}) async {
    _ticker?.cancel();
    final now = nowOverride ?? DateTime.now();
    final active = state.activeSession;
    if (active != null) {
      await ref.read(focusRepositoryProvider).cancelSession(
        sessionId: active.id,
        now: now,
      );
    }
    await ref
        .read(notificationServiceProvider)
        .cancel(NotificationIds.focusCompletionId);

    final prefs = ref.read(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    final seconds = state.customMinutes != null
        ? state.customMinutes! * 60
        : prefs.durationSecondsFor(state.selectedType);

    state = state.copyWith(
      clearActiveSession: true,
      plannedSeconds: seconds,
      remainingSeconds: seconds,
    );
  }

  /// Recomputes remaining seconds from wall-clock timestamps (e.g. on app resume).
  Future<void> syncWithClock({DateTime? nowOverride}) async {
    final active = state.activeSession;
    if (active == null || active.status != FocusSessionStatus.running) return;

    final now = nowOverride ?? DateTime.now();
    final remaining = active.remainingSecondsAt(now);
    if (remaining == 0) {
      await _completeActiveSession(now);
    } else {
      state = state.copyWith(remainingSeconds: remaining);
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      syncWithClock();
    });
  }

  Future<void> _completeActiveSession(DateTime now) async {
    _ticker?.cancel();
    final active = state.activeSession;
    if (active == null) return;

    final repo = ref.read(focusRepositoryProvider);
    await repo.completeSession(sessionId: active.id, now: now);
    await ref
        .read(notificationServiceProvider)
        .cancel(NotificationIds.focusCompletionId);

    final prefs = ref.read(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    var cycleCount = state.completedFocusCycleCount;
    FocusSessionType nextType;
    if (active.sessionType == FocusSessionType.focus) {
      cycleCount++;
      nextType = _nextTypeAfterFocus(cycleCount, prefs);
    } else {
      nextType = FocusSessionType.focus;
    }

    final nextSeconds = prefs.durationSecondsFor(nextType);
    state = state.copyWith(
      clearActiveSession: true,
      selectedType: nextType,
      clearCustomMinutes: true,
      completedFocusCycleCount: cycleCount,
      plannedSeconds: nextSeconds,
      remainingSeconds: nextSeconds,
    );
  }

  FocusSessionType _nextTypeAfterFocus(
    int completedFocusCount,
    FocusTimerPreferences prefs,
  ) {
    if (completedFocusCount > 0 &&
        completedFocusCount % prefs.sessionsBeforeLongBreak == 0) {
      return FocusSessionType.longBreak;
    }
    return FocusSessionType.shortBreak;
  }

  Future<void> _scheduleCompletionAlert(
    FocusSessionRecord session,
    DateTime now,
  ) async {
    final prefs = await ref
        .read(settingsRepositoryProvider)
        .readNotificationPreferences();
    if (!prefs.masterEnabled || !prefs.focusCompletionNotificationEnabled) {
      return;
    }
    final remaining = session.remainingSecondsAt(now);
    if (remaining <= 0) return;

    await ref.read(notificationServiceProvider).schedule(
          ScheduledNotificationSpec(
            id: NotificationIds.focusCompletionId,
            channelId: NotificationIds.focusChannelId,
            title: '${session.sessionType.label} complete',
            body: session.sessionType == FocusSessionType.focus
                ? 'Focus session recorded. Ready for a break?'
                : 'Break finished. Ready to focus again?',
            scheduledAt: now.add(Duration(seconds: remaining)),
            payload: 'focus:${session.id}',
          ),
        );
  }
}

final focusTimerControllerProvider =
    NotifierProvider<FocusTimerController, FocusTimerState>(
      FocusTimerController.new,
    );
