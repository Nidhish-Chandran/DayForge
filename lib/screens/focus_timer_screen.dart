import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/focus_models.dart';
import '../models/habit_models.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/focus_providers.dart';
import '../providers/habit_providers.dart';
import '../providers/task_providers.dart';
import '../widgets/section_header.dart';

/// Dedicated Focus Timer screen supporting Pomodoro cycles, custom durations,
/// timestamp-based countdown recovery, optional habit/task linking, and
/// session history tracking.
class FocusTimerScreen extends ConsumerStatefulWidget {
  const FocusTimerScreen({super.key});

  @override
  ConsumerState<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends ConsumerState<FocusTimerScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(focusTimerControllerProvider.notifier).recover();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(focusTimerControllerProvider.notifier).syncWithClock();
    }
  }

  Future<void> _showCustomDurationDialog() async {
    final controller = TextEditingController();
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Custom focus duration'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Minutes (1–180)',
            hintText: 'e.g. 50',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed >= 1 && parsed <= 180) {
                Navigator.of(context).pop(parsed);
              }
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (minutes != null) {
      ref
          .read(focusTimerControllerProvider.notifier)
          .setCustomDurationMinutes(minutes);
    }
  }

  Future<void> _showSettingsSheet() async {
    final current = ref.read(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    final focusCtrl = TextEditingController(text: '${current.focusMinutes}');
    final shortCtrl =
        TextEditingController(text: '${current.shortBreakMinutes}');
    final longCtrl = TextEditingController(text: '${current.longBreakMinutes}');
    final cycleCtrl =
        TextEditingController(text: '${current.sessionsBeforeLongBreak}');

    final updated = await showModalBottomSheet<FocusTimerPreferences>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pomodoro durations',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: focusCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Focus (min)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: shortCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Short break',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: longCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Long break',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: cycleCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Focuses before long',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final f = int.tryParse(focusCtrl.text.trim()) ?? 25;
                  final s = int.tryParse(shortCtrl.text.trim()) ?? 5;
                  final l = int.tryParse(longCtrl.text.trim()) ?? 15;
                  final c = int.tryParse(cycleCtrl.text.trim()) ?? 4;
                  Navigator.of(context).pop(
                    FocusTimerPreferences(
                      focusMinutes: f.clamp(1, 180),
                      shortBreakMinutes: s.clamp(1, 60),
                      longBreakMinutes: l.clamp(1, 90),
                      sessionsBeforeLongBreak: c.clamp(1, 12),
                    ),
                  );
                },
                child: const Text('Save durations'),
              ),
            ),
          ],
        ),
      ),
    );

    focusCtrl.dispose();
    shortCtrl.dispose();
    longCtrl.dispose();
    cycleCtrl.dispose();

    if (updated != null) {
      await ref
          .read(focusTimerControllerProvider.notifier)
          .savePreferences(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timerState = ref.watch(focusTimerControllerProvider);
    final controller = ref.read(focusTimerControllerProvider.notifier);
    final prefs = ref.watch(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    final habits =
        ref.watch(filteredHabitsProvider).value ?? const <ScheduledHabitEntry>[];
    final today = ref.watch(currentDateProvider);
    final taskBoard = ref.watch(taskBoardProvider).value;
    final tasks = <TaskItem>[
      if (taskBoard != null) ...taskBoard.dateTasks,
      if (taskBoard != null) ...taskBoard.overdueTasks,
    ].where((t) => t.status.isOpen).toList();
    final recentSessions =
        ref.watch(recentFocusSessionsProvider).value ?? const [];

    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus Timer'),
        actions: [
          IconButton(
            tooltip: 'Customize durations',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _showSettingsSheet,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final type in FocusSessionType.values)
                  ChoiceChip(
                    label: Text(type.label),
                    selected: timerState.selectedType == type &&
                        timerState.customMinutes == null,
                    onSelected: timerState.hasActiveSession
                        ? null
                        : (_) => controller.selectSessionType(type),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(
                    timerState.customMinutes != null
                        ? '${timerState.customMinutes}m custom'
                        : 'Custom',
                  ),
                  onPressed: timerState.hasActiveSession
                      ? null
                      : _showCustomDurationDialog,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Center(
              child: SizedBox(
                width: 228,
                height: 228,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 228,
                      height: 228,
                      child: CircularProgressIndicator(
                        value: timerState.progress,
                        strokeWidth: 10,
                        backgroundColor: scheme.surfaceContainerHigh,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          timerState.selectedType == FocusSessionType.focus
                              ? scheme.primary
                              : scheme.tertiary,
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timerState.formattedRemaining,
                          style: textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          timerState.selectedType.label,
                          style: textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${timerState.completedFocusCycleCount} focus done today '
                          '(long break every ${prefs.sessionsBeforeLongBreak})',
                          style: textTheme.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!timerState.hasActiveSession)
                  FilledButton.icon(
                    onPressed: controller.start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start'),
                  )
                else if (timerState.isRunning)
                  FilledButton.icon(
                    onPressed: controller.pause,
                    icon: const Icon(Icons.pause_rounded),
                    label: const Text('Pause'),
                  )
                else
                  FilledButton.icon(
                    onPressed: controller.resume,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Resume'),
                  ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: timerState.hasActiveSession ||
                          timerState.remainingSeconds != timerState.plannedSeconds
                      ? controller.reset
                      : null,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Card(
              color: scheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Remaining time is calculated from saved timestamps so the '
                  'countdown stays accurate after backgrounding or reopening. '
                  'Completing a session never automatically marks a habit or '
                  'task done.',
                  style: textTheme.bodySmall,
                ),
              ),
            ),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Link session (optional)'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    DropdownButtonFormField<int?>(
                      initialValue: habits.any(
                        (h) => h.habit.id == timerState.linkedHabitId,
                      )
                          ? timerState.linkedHabitId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Habit',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('None'),
                        ),
                        for (final entry in habits)
                          DropdownMenuItem<int?>(
                            value: entry.habit.id,
                            child: Text(entry.habit.title),
                          ),
                      ],
                      onChanged: timerState.hasActiveSession
                          ? null
                          : controller.setLinkedHabit,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      initialValue: tasks.any(
                        (t) => t.id == timerState.linkedTaskId,
                      )
                          ? timerState.linkedTaskId
                          : null,
                      decoration: InputDecoration(
                        labelText:
                            'Task (${DateFormatting.formatShortDate(today)})',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('None'),
                        ),
                        for (final task in tasks)
                          DropdownMenuItem<int?>(
                            value: task.id,
                            child: Text(task.title),
                          ),
                      ],
                      onChanged: timerState.hasActiveSession
                          ? null
                          : controller.setLinkedTask,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            const SectionHeader(title: 'Recent focus sessions'),
            const SizedBox(height: 8),
            if (recentSessions.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'No focus sessions recorded yet.',
                    style: textTheme.bodySmall,
                  ),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < recentSessions.length; i++) ...[
                      ListTile(
                        dense: true,
                        leading: Icon(
                          recentSessions[i].sessionType == FocusSessionType.focus
                              ? Icons.timer_outlined
                              : Icons.coffee_outlined,
                          size: 18,
                          color: recentSessions[i].status ==
                                  FocusSessionStatus.completed
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                        title: Text(
                          '${recentSessions[i].sessionType.label}'
                          '${recentSessions[i].linkedHabitTitle != null ? ' • ${recentSessions[i].linkedHabitTitle}' : ''}'
                          '${recentSessions[i].linkedTaskTitle != null ? ' • ${recentSessions[i].linkedTaskTitle}' : ''}',
                        ),
                        subtitle: Text(
                          '${DateFormatting.formatShortDate(recentSessions[i].startTimestamp)} • '
                          '${recentSessions[i].status.label}',
                        ),
                        trailing: Text(
                          recentSessions[i].status ==
                                      FocusSessionStatus.completed &&
                                  recentSessions[i].sessionType ==
                                      FocusSessionType.focus
                              ? DateFormatting.formatMinutesCompact(
                                  (recentSessions[i].actualFocusedSeconds / 60)
                                      .round(),
                                )
                              : '—',
                          style: textTheme.labelMedium,
                        ),
                      ),
                      if (i < recentSessions.length - 1) const Divider(),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
