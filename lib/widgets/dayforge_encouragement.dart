/// Calm, supportive, non-guilt-inducing copy helpers for DayForge.
///
/// Designed to celebrate small wins and gently welcome users starting fresh
/// after missed days — never harsh or overly gamified.
abstract final class DayForgeEncouragement {
  static String dailySummary({
    required int completedItems,
    required int totalItems,
    required bool hasFocusToday,
    required bool hasJournalToday,
  }) {
    if (totalItems == 0) {
      if (hasJournalToday || hasFocusToday) {
        return 'Quiet progress still counts. Take today at your own pace.';
      }
      return 'A fresh slate. Start with one small, meaningful step.';
    }
    final ratio = completedItems / totalItems;
    if (ratio >= 1.0) {
      return 'Every planned item for today is complete. Well done.';
    }
    if (ratio >= 0.6) {
      return 'Steady momentum today — finish strong or rest when ready.';
    }
    if (completedItems > 0) {
      return 'Good start. Small consistent steps build lasting calm.';
    }
    return 'Pick one small thing to begin — fresh starts are always welcome.';
  }

  static String habitDayTone({
    required int completed,
    required int scheduled,
    required int partial,
  }) {
    if (scheduled == 0) {
      return 'Rest day — space to recharge or plan ahead.';
    }
    if (completed >= scheduled) {
      return 'All scheduled habits complete today.';
    }
    if (completed > 0 || partial > 0) {
      return 'Progress over perfection — keep going gently.';
    }
    return 'Start with whichever habit feels easiest today.';
  }

  static String journalPrompt({required bool wroteToday}) {
    if (wroteToday) {
      return 'Today’s reflection is saved privately on your device.';
    }
    return 'Take a quiet minute to capture a thought or memory.';
  }
}
