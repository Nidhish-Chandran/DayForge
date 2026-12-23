import 'habit_models.dart';
import 'task_models.dart';

/// Combined read-only dashboard snapshot keeping habit and task systems separate.
class DashboardSummary {
  const DashboardSummary({
    required this.date,
    required this.habits,
    required this.tasks,
  });

  final DateTime date;
  final HabitOverview habits;
  final TaskOverview tasks;
}

/// Utility for canonical local calendar-day strings (`YYYY-MM-DD`), DST-safe
/// date arithmetic, and display labels.
class DateFormatting {
  DateFormatting._();

  static const _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const _shortWeekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const _months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const _shortMonths = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Normalizes any [DateTime] to local midnight (`year, month, day`).
  static DateTime dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  /// Adds [days] using local calendar components to avoid DST drift.
  static DateTime addDays(DateTime value, int days) {
    return DateTime(value.year, value.month, value.day + days);
  }

  /// Whole-day difference `b - a` using local calendar dates.
  static int daysBetween(DateTime a, DateTime b) {
    final start = DateTime.utc(a.year, a.month, a.day);
    final end = DateTime.utc(b.year, b.month, b.day);
    return end.difference(start).inDays;
  }

  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  static bool isBeforeDay(DateTime a, DateTime b) {
    return toIsoDate(a).compareTo(toIsoDate(b)) < 0;
  }

  static bool isAfterDay(DateTime a, DateTime b) {
    return toIsoDate(a).compareTo(toIsoDate(b)) > 0;
  }

  /// Formats a local date as canonical `YYYY-MM-DD` (never converts to UTC).
  static String toIsoDate(DateTime value) {
    final normalized = dateOnly(value);
    final month = normalized.month.toString().padLeft(2, '0');
    final day = normalized.day.toString().padLeft(2, '0');
    return '${normalized.year}-$month-$day';
  }

  /// Parses canonical `YYYY-MM-DD` strictly into a local calendar [DateTime].
  static DateTime parseIsoDate(String iso) {
    final parts = iso.split('-');
    if (parts.length != 3) {
      throw FormatException('Invalid ISO calendar date: $iso');
    }
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final day = int.parse(parts[2]);
    return DateTime(year, month, day);
  }

  static String formatHeaderDate(DateTime value) {
    final normalized = dateOnly(value);
    final weekday = _weekdays[normalized.weekday - 1];
    final month = _months[normalized.month - 1];
    return '$weekday, $month ${normalized.day}';
  }

  static String formatShortDate(DateTime value) {
    final normalized = dateOnly(value);
    final month = _shortMonths[normalized.month - 1];
    return '$month ${normalized.day}, ${normalized.year}';
  }

  static String formatMonthYear(DateTime value) {
    return '${_months[value.month - 1]} ${value.year}';
  }

  static String shortWeekdayLabel(int isoWeekday) {
    return _shortWeekdays[isoWeekday - 1];
  }

  static String formatDuration(int? totalMinutes) {
    if (totalMinutes == null || totalMinutes <= 0) {
      return 'No duration target';
    }
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours > 0 && minutes > 0) {
      return '${hours}h ${minutes}m';
    }
    if (hours > 0) {
      return '${hours}h';
    }
    return '${minutes}m';
  }

  static String formatMinutesCompact(int totalMinutes) {
    if (totalMinutes <= 0) {
      return '0m';
    }
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours > 0 && minutes > 0) {
      return '${hours}h ${minutes}m';
    }
    if (hours > 0) {
      return '${hours}h';
    }
    return '${minutes}m';
  }

  static String formatTimeOfDay(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final paddedMinute = minute.toString().padLeft(2, '0');
    return '$displayHour:$paddedMinute $period';
  }
}
