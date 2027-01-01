import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../theme/app_theme.dart';
import 'inline_banner.dart';

/// Result returned from [showHabitCompletionSheet].
class HabitCompletionUpdate {
  const HabitCompletionUpdate({
    required this.status,
    this.actualDurationMinutes,
    this.notes = '',
  });

  final HabitOccurrenceStatus status;
  final int? actualDurationMinutes;
  final String notes;
}

/// Opens a modal bottom sheet to record completion status, actual partial
/// duration, and optional note for a single habit occurrence date.
Future<HabitCompletionUpdate?> showHabitCompletionSheet({
  required BuildContext context,
  required HabitDefinition habit,
  required DateTime date,
  required bool isPastDate,
  HabitOccurrenceRecord? existing,
}) {
  return showModalBottomSheet<HabitCompletionUpdate>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _HabitCompletionSheetContent(
      habit: habit,
      date: date,
      isPastDate: isPastDate,
      existing: existing,
    ),
  );
}

class _HabitCompletionSheetContent extends StatefulWidget {
  const _HabitCompletionSheetContent({
    required this.habit,
    required this.date,
    required this.isPastDate,
    this.existing,
  });

  final HabitDefinition habit;
  final DateTime date;
  final bool isPastDate;
  final HabitOccurrenceRecord? existing;

  @override
  State<_HabitCompletionSheetContent> createState() =>
      _HabitCompletionSheetContentState();
}

class _HabitCompletionSheetContentState
    extends State<_HabitCompletionSheetContent> {
  late HabitOccurrenceStatus _status;
  late final TextEditingController _minutesController;
  late final TextEditingController _notesController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existingStatus = widget.existing?.status;
    _status = (existingStatus == null ||
            existingStatus == HabitOccurrenceStatus.pending)
        ? HabitOccurrenceStatus.completed
        : existingStatus;
    final initialMinutes = widget.existing?.actualDurationMinutes;
    _minutesController = TextEditingController(
      text: initialMinutes != null ? '$initialMinutes' : '',
    );
    _notesController = TextEditingController(
      text: widget.existing?.notes ?? '',
    );
  }

  @override
  void dispose() {
    _minutesController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _save() {
    int? minutes;
    final rawMinutes = _minutesController.text.trim();
    if (_status == HabitOccurrenceStatus.partial) {
      if (rawMinutes.isEmpty) {
        setState(
          () => _errorText = 'Enter actual minutes for partial progress.',
        );
        return;
      }
      final parsed = int.tryParse(rawMinutes);
      if (parsed == null || parsed <= 0) {
        setState(() => _errorText = 'Enter a whole number greater than 0.');
        return;
      }
      if (widget.habit.targetDurationMinutes != null &&
          parsed >= widget.habit.targetDurationMinutes!) {
        setState(
          () => _errorText =
              'Reached full target (${widget.habit.targetDurationMinutes}m) — '
              'choose Completed instead.',
        );
        return;
      }
      minutes = parsed;
    } else if (rawMinutes.isNotEmpty) {
      final parsed = int.tryParse(rawMinutes);
      if (parsed == null || parsed < 0) {
        setState(() => _errorText = 'Actual minutes must be 0 or higher.');
        return;
      }
      minutes = parsed;
    }

    Navigator.of(context).pop(
      HabitCompletionUpdate(
        status: _status,
        actualDurationMinutes: minutes,
        notes: _notesController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final statuses = [
      HabitOccurrenceStatus.completed,
      HabitOccurrenceStatus.partial,
      HabitOccurrenceStatus.skipped,
      HabitOccurrenceStatus.pending,
      if (widget.isPastDate) HabitOccurrenceStatus.missed,
    ];

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xxs,
        AppSpacing.lg,
        AppSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.habit.title, style: textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              '${DateFormatting.formatShortDate(widget.date)} • '
              '${DateFormatting.formatDuration(widget.habit.targetDurationMinutes)}',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Status', style: textTheme.labelLarge),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final status in statuses)
                  ChoiceChip(
                    label: Text(status.label),
                    selected: _status == status,
                    onSelected: (_) {
                      setState(() {
                        _status = status;
                        _errorText = null;
                      });
                    },
                  ),
              ],
            ),
            if (_status == HabitOccurrenceStatus.partial ||
                _status == HabitOccurrenceStatus.completed) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _minutesController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: _status == HabitOccurrenceStatus.partial
                      ? 'Actual minutes completed *'
                      : 'Actual minutes (optional)',
                  hintText: widget.habit.targetDurationMinutes != null
                      ? 'Target: ${widget.habit.targetDurationMinutes} min'
                      : 'e.g. 15',
                  errorText: _errorText,
                ),
                onChanged: (_) {
                  if (_errorText != null) {
                    setState(() => _errorText = null);
                  }
                },
              ),
              if (_status == HabitOccurrenceStatus.partial) ...[
                const SizedBox(height: AppSpacing.xs),
                const InlineBanner(
                  message:
                      'Partial completion tracks real effort separately and '
                      'does not count as a full completion for streaks.',
                  tone: InlineBannerTone.warning,
                  icon: Icons.timelapse_rounded,
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'Add a quick reflection',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                child: const Text('Save status'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
