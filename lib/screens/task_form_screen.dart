import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/notification_models.dart';
import '../models/task_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/task_providers.dart';

/// Full-screen Add / Edit Task form with validation and optional subtasks.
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
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New task category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Category name',
            hintText: 'e.g. Work, Errands, Personal',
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
              final value = controller.text.trim();
              if (value.isNotEmpty) {
                Navigator.of(context).pop(value);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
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
    final categoriesAsync = ref.watch(taskCategoriesProvider);
    final categories = categoriesAsync.value ?? const <TaskCategoryItem>[];
    final today = ref.watch(currentDateProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (_errorBanner != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.error.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.error.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _errorBanner!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _titleController,
                maxLength: 160,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Task title *',
                  hintText: 'e.g. Submit electricity meter reading',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Task title is required.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Add details, links, or notes',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text('Category', style: textTheme.titleSmall),
                  ),
                  TextButton.icon(
                    onPressed: _addCategoryDialog,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('New category'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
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
              const SizedBox(height: 20),
              Text('Schedule', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.event_rounded),
                      title: const Text('Assigned date'),
                      subtitle: Text(
                        DateFormatting.formatShortDate(_scheduledDate),
                      ),
                      trailing: const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                      ),
                      onTap: _pickScheduledDate,
                    ),
                    const Divider(),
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
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              tooltip: 'Clear deadline',
                              onPressed: () => setState(() => _deadline = null),
                            )
                          : const Icon(Icons.add_alarm_rounded, size: 18),
                      onTap: _pickDeadline,
                    ),
                    if (_deadline != null) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: DropdownButtonFormField<int>(
                          initialValue: _reminderMinutesBefore ??
                              TaskReminderTiming.useDefault,
                          decoration: const InputDecoration(
                            labelText: 'Deadline reminder',
                            border: OutlineInputBorder(),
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
                              _reminderMinutesBefore =
                                  (value == null ||
                                          value ==
                                              TaskReminderTiming.useDefault)
                                      ? null
                                      : value;
                            });
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Priority', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final priority in TaskPriority.values)
                    ChoiceChip(
                      label: Text(priority.label),
                      selected: _priority == priority,
                      onSelected: (_) => setState(() => _priority = priority),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _durationController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Estimated duration in minutes (optional)',
                  hintText: 'e.g. 30',
                  border: OutlineInputBorder(),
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
              const SizedBox(height: 20),
              Text('Status', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final status in TaskStatus.values)
                    ChoiceChip(
                      label: Text(status.label),
                      selected: _status == status,
                      onSelected: (_) => setState(() => _status = status),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Subtasks / checklist (optional)', style: textTheme.titleSmall),
              const SizedBox(height: 8),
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
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: _addSubtask,
                    icon: const Icon(Icons.add_rounded),
                    tooltip: 'Add subtask',
                  ),
                ],
              ),
              if (_subtasks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < _subtasks.length; i++) ...[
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
                        if (i < _subtasks.length - 1) const Divider(),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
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
