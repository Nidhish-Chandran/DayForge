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
import '../theme/app_theme.dart';
import '../widgets/app_pill.dart';
import '../widgets/grouped_card.dart';
import '../widgets/section_header.dart';

/// Distraction-free Focus Timer screen with Pomodoro cycles, custom durations,
/// timestamp-based recovery, optional habit/task linking, and session history.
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
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => const _CustomDurationDialog(),
    );
    if (minutes != null) {
      ref
          .read(focusTimerControllerProvider.notifier)
          .setCustomDurationMinutes(minutes);
    }
  }

  Future<void> _showSettingsSheet() async {
    final current = ref.read(focusTimerPreferencesProvider).value ??
        FocusTimerPreferences.defaults;
    final updated = await showModalBottomSheet<FocusTimerPreferences>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PomodoroSettingsSheet(current: current),
    );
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
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final isBreak = timerState.selectedType != FocusSessionType.focus;
    final ringColor = isBreak ? semantic.info : scheme.primary;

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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
            // Mode selector
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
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
            const SizedBox(height: AppSpacing.xl),

            // Calm distraction-free countdown ring
            Center(
              child: SizedBox(
                width: 248,
                height: 248,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 248,
                      height: 248,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: timerState.progress,
                          end: timerState.progress,
                        ),
                        duration: (MediaQuery.maybeOf(context)?.disableAnimations ?? false)
                            ? Duration.zero
                            : AppMotion.standard,
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) =>
                            CircularProgressIndicator(
                          value: value,
                          strokeWidth: 10,
                          strokeCap: StrokeCap.round,
                          backgroundColor: scheme.surfaceContainerHigh,
                          valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppPill(
                          label: timerState.selectedType.label,
                          foreground: ringColor,
                          background: isBreak
                              ? semantic.infoContainer
                              : scheme.primaryContainer,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          timerState.formattedRemaining,
                          style: textTheme.displayMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                            color: scheme.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${timerState.completedFocusCycleCount} focus done '
                          '(long break / ${prefs.sessionsBeforeLongBreak})',
                          style: textTheme.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Primary controls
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
                const SizedBox(width: AppSpacing.sm),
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
            const SizedBox(height: AppSpacing.xl),

            // Optional habit/task linking
            const SectionHeader(title: 'Link session (optional)'),
            const SizedBox(height: AppSpacing.xs),
            Card(
              child: Padding(
                padding: AppSpacing.cardPadding,
                child: Column(
                  children: [
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: habits.any(
                        (h) => h.habit.id == timerState.linkedHabitId,
                      )
                          ? timerState.linkedHabitId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Habit',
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
                            child: Text(
                              entry.habit.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: timerState.hasActiveSession
                          ? null
                          : controller.setLinkedHabit,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: tasks.any(
                        (t) => t.id == timerState.linkedTaskId,
                      )
                          ? timerState.linkedTaskId
                          : null,
                      decoration: InputDecoration(
                        labelText:
                            'Task (${DateFormatting.formatShortDate(today)})',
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
                            child: Text(
                              task.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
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
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Remaining time uses saved timestamps so it stays accurate after '
              'backgrounding. Completing a session never marks a habit or task '
              'done automatically.',
              style: textTheme.labelSmall,
            ),
            const SizedBox(height: AppSpacing.xl),

            // Recent sessions
            const SectionHeader(title: 'Recent focus sessions'),
            const SizedBox(height: AppSpacing.xs),
            if (recentSessions.isEmpty)
              Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Text(
                    'No focus sessions recorded yet.',
                    style: textTheme.bodySmall,
                  ),
                ),
              )
            else
              GroupedCard(
                children: [
                  for (final session in recentSessions)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        session.sessionType == FocusSessionType.focus
                            ? Icons.timer_outlined
                            : Icons.coffee_outlined,
                        size: AppIconSizes.sm,
                        color: session.status == FocusSessionStatus.completed
                            ? semantic.success
                            : scheme.onSurfaceVariant,
                      ),
                      title: Text(
                        '${session.sessionType.label}'
                        '${session.linkedHabitTitle != null ? ' • ${session.linkedHabitTitle}' : ''}'
                        '${session.linkedTaskTitle != null ? ' • ${session.linkedTaskTitle}' : ''}',
                      ),
                      subtitle: Text(
                        '${DateFormatting.formatShortDate(session.startTimestamp)} • '
                        '${session.status.label}',
                      ),
                      trailing: Text(
                        session.status == FocusSessionStatus.completed &&
                                session.sessionType == FocusSessionType.focus
                            ? DateFormatting.formatMinutesCompact(
                                (session.actualFocusedSeconds / 60).round(),
                              )
                            : '—',
                        style: textTheme.labelMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CustomDurationDialog extends StatefulWidget {
  const _CustomDurationDialog();

  @override
  State<_CustomDurationDialog> createState() => _CustomDurationDialogState();
}

class _CustomDurationDialogState extends State<_CustomDurationDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed != null && parsed >= 1 && parsed <= 180) {
      Navigator.of(context).pop(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Custom focus duration'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        onSubmitted: (_) => _apply(),
        decoration: const InputDecoration(
          labelText: 'Minutes (1–180)',
          hintText: 'e.g. 50',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _apply, child: const Text('Apply')),
      ],
    );
  }
}

class _PomodoroSettingsSheet extends StatefulWidget {
  const _PomodoroSettingsSheet({required this.current});

  final FocusTimerPreferences current;

  @override
  State<_PomodoroSettingsSheet> createState() => _PomodoroSettingsSheetState();
}

class _PomodoroSettingsSheetState extends State<_PomodoroSettingsSheet> {
  late final TextEditingController _focusCtrl;
  late final TextEditingController _shortCtrl;
  late final TextEditingController _longCtrl;
  late final TextEditingController _cycleCtrl;

  @override
  void initState() {
    super.initState();
    _focusCtrl = TextEditingController(text: '${widget.current.focusMinutes}');
    _shortCtrl =
        TextEditingController(text: '${widget.current.shortBreakMinutes}');
    _longCtrl =
        TextEditingController(text: '${widget.current.longBreakMinutes}');
    _cycleCtrl = TextEditingController(
      text: '${widget.current.sessionsBeforeLongBreak}',
    );
  }

  @override
  void dispose() {
    _focusCtrl.dispose();
    _shortCtrl.dispose();
    _longCtrl.dispose();
    _cycleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xxs,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pomodoro durations',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _focusCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Focus (min)'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _shortCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Short break'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _longCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Long break'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _cycleCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Focuses before long'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final f = int.tryParse(_focusCtrl.text.trim()) ?? 25;
                final s = int.tryParse(_shortCtrl.text.trim()) ?? 5;
                final l = int.tryParse(_longCtrl.text.trim()) ?? 15;
                final c = int.tryParse(_cycleCtrl.text.trim()) ?? 4;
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
    );
  }
}
