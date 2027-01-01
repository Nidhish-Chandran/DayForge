import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/notification_models.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/task_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/grouped_card.dart';
import '../widgets/inline_banner.dart';
import '../widgets/section_header.dart';

/// Redesigned Add / Edit Task form with grouped sections, token-based
/// validation feedback, and lifecycle-safe category creation dialog.
class TaskFormScreen extends ConsumerStatefulWidget {
  const TaskFormScreen({
    super.key,
    this.existing,
    this.initialDate,
  });

  final TaskItem? existing;
  final DateTime? initialDate;

  bool get isEditing => existing != null;

  @override
  ConsumerState<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends ConsumerState<TaskFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;
  late final TextEditingController _subtaskInputController;

  late DateTime _scheduledDate;
  DateTime? _deadline;
  int? _reminderMinutesBefore;
  int? _categoryId;
  late TaskPriority _priority;
  late TaskStatus _status;
  late List<TaskSubtaskDraft> _subtasks;

  String? _errorBanner;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _durationController = TextEditingController(
      text: existing?.estimatedDurationMinutes != null
          ? '${existing!.estimatedDurationMinutes}'
          : '',
    );
    _subtaskInputController = TextEditingController();

    _scheduledDate = existing != null
        ? DateFormatting.parseIsoDate(existing.scheduledDate)
        : DateFormatting.dateOnly(widget.initialDate ?? DateTime.now());
    _deadline = existing?.deadline;
    _reminderMinutesBefore = existing?.reminderMinutesBefore;
    _categoryId = existing?.categoryId;
    _priority = existing?.priority ?? TaskPriority.medium;
    _status = existing?.status ?? TaskStatus.pending;
    _subtasks = existing != null
        ? existing.subtasks
              .map(
                (item) => TaskSubtaskDraft(
                  id: item.id,
                  title: item.title,
                  isCompleted: item.isCompleted,
                ),
              )
              .toList()
        : [];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    _subtaskInputController.dispose();
    super.dispose();
  }

  Future<void> _pickScheduledDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _scheduledDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => _scheduledDate = DateFormatting.dateOnly(picked));
  }

  Future<void> _pickDeadline() async {
    final baseDate = _deadline ?? _scheduledDate;
    final date = await showDatePicker(
      context: context,
      initialDate: baseDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: _deadline != null
          ? TimeOfDay(hour: _deadline!.hour, minute: _deadline!.minute)
          : const TimeOfDay(hour: 18, minute: 0),
    );

    setState(() {
      _deadline = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? 0,
        time?.minute ?? 0,
      );
    });
  }

  Future<void> _addCategoryDialog() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NewTaskCategoryDialog(),
    );
    if (name == null || name.isEmpty) return;

    final created = await ref.read(taskControllerProvider).createCategory(name);
    if (mounted) {
      setState(() => _categoryId = created.id);
    }
  }

  void _addSubtask() {
    final title = _subtaskInputController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorBanner = 'Enter a subtask title before adding.');
      return;
    }
    setState(() {
      _subtasks.add(TaskSubtaskDraft(title: title));
      _subtaskInputController.clear();
      _errorBanner = null;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorBanner = null);

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final rawDuration = _durationController.text.trim();
    final duration = rawDuration.isEmpty ? null : int.tryParse(rawDuration);

    final draft = TaskDraft(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      categoryId: _categoryId,
      scheduledDate: _scheduledDate,
      deadline: _deadline,
      reminderMinutesBefore: _deadline != null ? _reminderMinutesBefore : null,
      priority: _priority,
      status: _status,
      estimatedDurationMinutes: duration,
      subtasks: _subtasks,
    );

    setState(() => _saving = true);
    try {
      final controller = ref.read(taskControllerProvider);
      if (widget.isEditing) {
        await controller.updateTask(widget.existing!.id, draft);
      } else {
        await controller.createTask(draft);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorBanner = error.toString();
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(taskCategoriesProvider).value ?? const <TaskCategoryItem>[];
    final today = ref.watch(currentDateProvider);

    if (!widget.isEditing &&
        widget.initialDate == null &&
        DateFormatting.isSameDay(
          _scheduledDate,
          DateFormatting.dateOnly(DateTime.now()),
        ) &&
        !DateFormatting.isSameDay(_scheduledDate, today)) {
      _scheduledDate = today;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit task' : 'New task'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.xxl,
            ),
            children: [
              if (_errorBanner != null) ...[
                InlineBanner(
                  message: _errorBanner!,
                  tone: InlineBannerTone.error,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              const SectionHeader(title: 'Details'),
              const SizedBox(height: AppSpacing.xs),
              TextFormField(
                controller: _titleController,
                maxLength: 160,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Task title *',
                  hintText: 'e.g. Submit electricity meter reading',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Task title is required.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Add details, links, or notes',
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SectionHeader(
                title: 'Category',
                trailingLabel: 'New category',
                onTrailingTap: _addCategoryDialog,
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('None'),
                    selected: _categoryId == null,
                    onSelected: (_) => setState(() => _categoryId = null),
                  ),
                  for (final category in categories)
                    ChoiceChip(
                      label: Text(category.name),
                      selected: _categoryId == category.id,
                      onSelected: (_) =>
                          setState(() => _categoryId = category.id),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Schedule & deadline'),
              const SizedBox(height: AppSpacing.xs),
              GroupedCard(
                children: [
                  ListTile(
                    leading: const Icon(Icons.event_rounded),
                    title: const Text('Assigned date'),
                    subtitle: Text(
                      DateFormatting.formatShortDate(_scheduledDate),
                    ),
                    trailing: const Icon(
                      Icons.calendar_today_rounded,
                      size: AppIconSizes.sm,
                    ),
                    onTap: _pickScheduledDate,
                  ),
                  ListTile(
                    leading: const Icon(Icons.schedule_rounded),
                    title: const Text('Deadline / time (optional)'),
                    subtitle: Text(
                      _deadline != null
                          ? '${DateFormatting.formatShortDate(_deadline!)}'
                                '${_deadline!.hour == 0 && _deadline!.minute == 0 ? '' : ' at ${DateFormatting.formatTimeOfDay(_deadline!.hour, _deadline!.minute)}'}'
                          : 'No deadline set',
                    ),
                    trailing: _deadline != null
                        ? IconButton(
                            icon: const Icon(
                              Icons.clear_rounded,
                              size: AppIconSizes.sm,
                            ),
                            tooltip: 'Clear deadline',
                            onPressed: () => setState(() => _deadline = null),
                          )
                        : const Icon(
                            Icons.add_alarm_rounded,
                            size: AppIconSizes.sm,
                          ),
                    onTap: _pickDeadline,
                  ),
                  if (_deadline != null)
                    Padding(
                      padding: AppSpacing.cardPadding,
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: _reminderMinutesBefore ??
                            TaskReminderTiming.useDefault,
                        decoration: const InputDecoration(
                          labelText: 'Deadline reminder',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<int>(
                            value: TaskReminderTiming.useDefault,
                            child: Text('Use default setting'),
                          ),
                          for (final minutes
                              in TaskReminderTiming.defaultChoices)
                            DropdownMenuItem<int>(
                              value: minutes,
                              child: Text(
                                TaskReminderTiming.labelFor(minutes),
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _reminderMinutesBefore = (value == null ||
                                    value == TaskReminderTiming.useDefault)
                                ? null
                                : value;
                          });
                        },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Priority'),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final priority in TaskPriority.values)
                    ChoiceChip(
                      label: Text(priority.label),
                      selected: _priority == priority,
                      onSelected: (_) => setState(() => _priority = priority),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Estimate & status'),
              const SizedBox(height: AppSpacing.xs),
              TextFormField(
                controller: _durationController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Estimated duration in minutes (optional)',
                  hintText: 'e.g. 30',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final parsed = int.tryParse(value.trim());
                  if (parsed == null || parsed < 0 || parsed > 1440) {
                    return 'Enter a whole number between 0 and 1440.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final status in TaskStatus.values)
                    ChoiceChip(
                      label: Text(status.label),
                      selected: _status == status,
                      onSelected: (_) => setState(() => _status = status),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Subtasks / checklist (optional)'),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _subtaskInputController,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addSubtask(),
                      decoration: const InputDecoration(
                        labelText: 'Add subtask',
                        hintText: 'e.g. Gather documents',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.filledTonal(
                    onPressed: _addSubtask,
                    icon: const Icon(Icons.add_rounded),
                    tooltip: 'Add subtask',
                  ),
                ],
              ),
              if (_subtasks.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                GroupedCard(
                  children: [
                    for (var i = 0; i < _subtasks.length; i++)
                      CheckboxListTile(
                        value: _subtasks[i].isCompleted,
                        title: Text(_subtasks[i].title),
                        controlAffinity: ListTileControlAffinity.leading,
                        secondary: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          tooltip: 'Remove subtask',
                          onPressed: () =>
                              setState(() => _subtasks.removeAt(i)),
                        ),
                        onChanged: (checked) {
                          setState(() {
                            _subtasks[i] = TaskSubtaskDraft(
                              id: _subtasks[i].id,
                              title: _subtasks[i].title,
                              isCompleted: checked ?? false,
                            );
                          });
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  _saving
                      ? 'Saving...'
                      : widget.isEditing
                      ? 'Save changes'
                      : 'Create task',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewTaskCategoryDialog extends StatefulWidget {
  const _NewTaskCategoryDialog();

  @override
  State<_NewTaskCategoryDialog> createState() => _NewTaskCategoryDialogState();
}

class _NewTaskCategoryDialogState extends State<_NewTaskCategoryDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isNotEmpty) {
      Navigator.of(context).pop(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New task category'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(
          labelText: 'Category name',
          hintText: 'e.g. Work, Errands, Personal',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
