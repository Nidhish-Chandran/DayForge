import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/focus_models.dart';

/// Persistence layer for Pomodoro and custom Focus Timer sessions.
class FocusRepository {
  FocusRepository(this._database);

  final AppDatabase _database;

  Stream<FocusSessionRecord?> watchActiveSession() {
    final query = _database.select(_database.focusSessions)
      ..where(
        (t) =>
            t.status.equals(FocusSessionStatus.running.storageValue) |
            t.status.equals(FocusSessionStatus.paused.storageValue),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.startTimestamp)])
      ..limit(1);

    return query.watchSingleOrNull().asyncMap((row) async {
      if (row == null) return null;
      return _mapWithLinks(row);
    });
  }

  Stream<List<FocusSessionRecord>> watchRecentSessions({int limit = 25}) {
    final query = _database.select(_database.focusSessions)
      ..orderBy([(t) => OrderingTerm.desc(t.startTimestamp)])
      ..limit(limit);

    return query.watch().asyncMap((rows) async {
      final result = <FocusSessionRecord>[];
      for (final row in rows) {
        result.add(await _mapWithLinks(row));
      }
      return result;
    });
  }

  Future<int> countCompletedFocusSessionsToday(DateTime today) async {
    final start = DateTime(today.year, today.month, today.day);
    final end = start.add(const Duration(days: 1));
    final rows = await (_database.select(_database.focusSessions)
          ..where(
            (t) =>
                t.sessionType.equals(FocusSessionType.focus.storageValue) &
                t.status.equals(FocusSessionStatus.completed.storageValue) &
                t.startTimestamp.isBiggerOrEqualValue(start) &
                t.startTimestamp.isSmallerThanValue(end),
          ))
        .get();
    return rows.length;
  }

  Future<FocusSessionRecord> startSession({
    required String sessionKey,
    required FocusSessionType sessionType,
    required int plannedDurationSeconds,
    required DateTime now,
    int? linkedHabitId,
    int? linkedTaskId,
    String notes = '',
  }) async {
    if (plannedDurationSeconds <= 0) {
      throw ArgumentError('Planned duration must be greater than zero.');
    }

    return _database.transaction(() async {
      // Idempotent guard against duplicate sessionKey.
      final existing = await (_database.select(_database.focusSessions)
            ..where((t) => t.sessionKey.equals(sessionKey)))
          .getSingleOrNull();
      if (existing != null) {
        return _mapWithLinks(existing);
      }

      // Mark any older dangling active session as interrupted.
      await (_database.update(_database.focusSessions)
            ..where(
              (t) =>
                  t.status.equals(FocusSessionStatus.running.storageValue) |
                  t.status.equals(FocusSessionStatus.paused.storageValue),
            ))
          .write(
        FocusSessionsCompanion(
          status: Value(FocusSessionStatus.interrupted.storageValue),
          endTimestamp: Value(now),
          lastResumedAt: const Value(null),
        ),
      );

      final id = await _database.into(_database.focusSessions).insert(
        FocusSessionsCompanion.insert(
          sessionKey: sessionKey,
          sessionType: Value(sessionType.storageValue),
          status: Value(FocusSessionStatus.running.storageValue),
          startTimestamp: now,
          plannedDurationSeconds: plannedDurationSeconds,
          actualFocusedSeconds: const Value(0),
          lastResumedAt: Value(now),
          accumulatedSeconds: const Value(0),
          linkedHabitId: Value(linkedHabitId),
          linkedTaskId: Value(linkedTaskId),
          notes: Value(notes.trim()),
        ),
      );

      final row = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(id)))
          .getSingle();
      return _mapWithLinks(row);
    });
  }

  Future<FocusSessionRecord?> pauseSession({
    required int sessionId,
    required DateTime now,
  }) async {
    return _database.transaction(() async {
      final row = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingleOrNull();
      if (row == null ||
          row.status != FocusSessionStatus.running.storageValue) {
        return row == null ? null : _mapWithLinks(row);
      }

      final extra = row.lastResumedAt != null
          ? now.difference(row.lastResumedAt!).inSeconds
          : 0;
      final accrued = (row.accumulatedSeconds + (extra > 0 ? extra : 0))
          .clamp(0, row.plannedDurationSeconds);

      await (_database.update(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(
        FocusSessionsCompanion(
          status: Value(FocusSessionStatus.paused.storageValue),
          accumulatedSeconds: Value(accrued),
          lastResumedAt: const Value(null),
        ),
      );

      final updated = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
      return _mapWithLinks(updated);
    });
  }

  Future<FocusSessionRecord?> resumeSession({
    required int sessionId,
    required DateTime now,
  }) async {
    return _database.transaction(() async {
      final row = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingleOrNull();
      if (row == null ||
          row.status != FocusSessionStatus.paused.storageValue) {
        return row == null ? null : _mapWithLinks(row);
      }

      await (_database.update(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(
        FocusSessionsCompanion(
          status: Value(FocusSessionStatus.running.storageValue),
          lastResumedAt: Value(now),
        ),
      );

      final updated = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
      return _mapWithLinks(updated);
    });
  }

  Future<FocusSessionRecord?> completeSession({
    required int sessionId,
    required DateTime now,
  }) async {
    return _database.transaction(() async {
      final row = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingleOrNull();
      if (row == null) return null;

      final isFocus = row.sessionType == FocusSessionType.focus.storageValue;
      await (_database.update(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(
        FocusSessionsCompanion(
          status: Value(FocusSessionStatus.completed.storageValue),
          endTimestamp: Value(now),
          lastResumedAt: const Value(null),
          accumulatedSeconds: Value(row.plannedDurationSeconds),
          actualFocusedSeconds: Value(
            isFocus ? row.plannedDurationSeconds : 0,
          ),
        ),
      );

      final updated = await (_database.select(_database.focusSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
      return _mapWithLinks(updated);
    });
  }

  Future<void> cancelSession({
    required int sessionId,
    required DateTime now,
    bool markInterrupted = false,
  }) async {
    await (_database.update(_database.focusSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(
      FocusSessionsCompanion(
        status: Value(
          markInterrupted
              ? FocusSessionStatus.interrupted.storageValue
              : FocusSessionStatus.cancelled.storageValue,
        ),
        endTimestamp: Value(now),
        lastResumedAt: const Value(null),
        actualFocusedSeconds: const Value(0),
      ),
    );
  }

  /// Reconciles active sessions on app start using wall-clock timestamps.
  ///
  /// - If a `running` session's planned duration already elapsed, marks it
  ///   `completed`.
  /// - Otherwise returns it so the Focus Timer UI can show exact remaining time.
  Future<FocusSessionRecord?> recoverActiveSession({required DateTime now}) async {
    final query = _database.select(_database.focusSessions)
      ..where(
        (t) =>
            t.status.equals(FocusSessionStatus.running.storageValue) |
            t.status.equals(FocusSessionStatus.paused.storageValue),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.startTimestamp)])
      ..limit(1);
    final active = await query.getSingleOrNull();

    if (active == null) return null;
    final mapped = await _mapWithLinks(active);

    if (mapped.status == FocusSessionStatus.running &&
        mapped.remainingSecondsAt(now) == 0) {
      return completeSession(sessionId: mapped.id, now: now);
    }

    return mapped;
  }

  Future<FocusSessionRecord> _mapWithLinks(FocusSession row) async {
    String? habitTitle;
    if (row.linkedHabitId != null) {
      final habit = await (_database.select(_database.habits)
            ..where((t) => t.id.equals(row.linkedHabitId!)))
          .getSingleOrNull();
      habitTitle = habit?.title;
    }

    String? taskTitle;
    if (row.linkedTaskId != null) {
      final task = await (_database.select(_database.tasks)
            ..where((t) => t.id.equals(row.linkedTaskId!)))
          .getSingleOrNull();
      taskTitle = task?.title;
    }

    return FocusSessionRecord(
      id: row.id,
      sessionKey: row.sessionKey,
      sessionType: FocusSessionType.fromStorage(row.sessionType),
      status: FocusSessionStatus.fromStorage(row.status),
      startTimestamp: row.startTimestamp,
      endTimestamp: row.endTimestamp,
      plannedDurationSeconds: row.plannedDurationSeconds,
      actualFocusedSeconds: row.actualFocusedSeconds,
      lastResumedAt: row.lastResumedAt,
      accumulatedSeconds: row.accumulatedSeconds,
      linkedHabitId: row.linkedHabitId,
      linkedHabitTitle: habitTitle,
      linkedTaskId: row.linkedTaskId,
      linkedTaskTitle: taskTitle,
      notes: row.notes,
    );
  }
}
