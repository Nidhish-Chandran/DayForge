import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/habit_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/habit_providers.dart';

/// Full-screen Add / Edit Habit form with input validation.
class HabitFormScreen extends ConsumerStatefulWidget {
  const HabitFormScreen({super.key, this.existing});

  final HabitDefinition? existing;

  bool get isEditing => existing != null;

  @override
  ConsumerState<HabitFormScreen> createState() => _HabitFormScreenState();
}

class _HabitFormScreenState extends ConsumerState<HabitFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;

  late HabitScheduleType _scheduleType;
  late Set<int> _selectedWeekdays;
  late DateTime _startDate;
  DateTime? _endDate;
  int? _categoryId;
  TimeOfDay? _reminderTime;
  bool _reminderEnabled = true;

  String? _validationBanner;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final defaultToday = DateFormatting.dateOnly(DateTime.now());

    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );

    final totalMinutes = existing?.targetDurationMinutes ?? 0;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    _hoursController = TextEditingController(text: hours > 0 ? '$hours' : '');
    _minutesController = TextEditingController(
      text: minutes > 0 ? '$minutes' : '',
    );

    _scheduleType = existing?.scheduleType ?? HabitScheduleType.daily;
    _selectedWeekdays = existing != null
        ? Set<int>.from(existing.customWeekdays)
        : <int>{DateTime.monday, DateTime.wednesday, DateTime.friday};
    _startDate = existing != null
        ? DateFormatting.parseIsoDate(existing.startDate)
        : defaultToday;
    _endDate = existing?.endDate != null
        ? DateFormatting.parseIsoDate(existing!.endDate!)
        : null;
    _categoryId = existing?.categoryId;
    if (existing?.reminderHour != null && existing?.reminderMinute != null) {
      _reminderTime = TimeOfDay(
        hour: existing!.reminderHour!,
        minute: existing.reminderMinute!,
      );
    }
    _reminderEnabled = existing?.reminderEnabled ?? true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _startDate = DateFormatting.dateOnly(picked);
      if (_endDate != null &&
          DateFormatting.isBeforeDay(_endDate!, _startDate)) {
        _validationBanner = 'End date cannot be earlier than start date.';
      } else {
        _validationBanner = null;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _startDate,
      firstDate: _startDate,
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _endDate = DateFormatting.dateOnly(picked);
      _validationBanner = null;
    });
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime ?? const TimeOfDay(hour: 8, minute: 0),
    );
    if (picked == null) return;
    setState(() => _reminderTime = picked);
  }

  Future<void> _addCategoryDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New habit category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Category name',
            hintText: 'e.g. Health, Focus, Learning',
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

    final created = await ref.read(habitControllerProvider).createCategory(name);
    if (mounted) {
      setState(() => _categoryId = created.id);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _validationBanner = null);

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_scheduleType == HabitScheduleType.custom &&
        _selectedWeekdays.isEmpty) {
      setState(
        () => _validationBanner =
            'Select at least one weekday for a custom schedule.',
      );
      return;
    }

    if (_endDate != null && DateFormatting.isBeforeDay(_endDate!, _startDate)) {
      setState(
        () => _validationBanner = 'End date cannot be earlier than start date.',
      );
      return;
    }

    final hours = int.tryParse(_hoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_minutesController.text.trim()) ?? 0;
    final totalMinutes = hours * 60 + minutes;

    final draft = HabitDraft(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      categoryId: _categoryId,
      scheduleType: _scheduleType,
      customWeekdays: _scheduleType == HabitScheduleType.custom
          ? _selectedWeekdays
          : const {},
      targetDurationMinutes: totalMinutes > 0 ? totalMinutes : null,
      startDate: _startDate,
      endDate: _endDate,
      reminderHour: _reminderTime?.hour,
      reminderMinute: _reminderTime?.minute,
      reminderEnabled: _reminderEnabled,
    );

    setState(() => _saving = true);
    try {
      final controller = ref.read(habitControllerProvider);
      if (widget.isEditing) {
        await controller.updateHabit(widget.existing!.id, draft);
      } else {
        await controller.createHabit(draft);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _validationBanner = error.toString();
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(habitCategoriesProvider);
    final categories = categoriesAsync.value ?? const <HabitCategoryItem>[];
    final today = ref.watch(currentDateProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (!widget.isEditing &&
        DateFormatting.isSameDay(
          _startDate,
          DateFormatting.dateOnly(DateTime.now()),
        ) &&
        !DateFormatting.isSameDay(_startDate, today)) {
      _startDate = today;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit habit' : 'New habit'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (_validationBanner != null) ...[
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
                    _validationBanner!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _titleController,
                maxLength: 120,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Habit name *',
                  hintText: 'e.g. Morning reading',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Habit name is required.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Add context or motivation',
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
              Text('Target duration (optional)', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _hoursController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Hours',
                        hintText: '0',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = int.tryParse(value.trim());
                        if (parsed == null || parsed < 0 || parsed > 23) {
                          return '0–23';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _minutesController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Minutes',
                        hintText: '30',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = int.tryParse(value.trim());
                        if (parsed == null || parsed < 0 || parsed > 59) {
                          return '0–59';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Frequency', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in HabitScheduleType.values)
                    ChoiceChip(
                      label: Text(type.label),
                      selected: _scheduleType == type,
                      onSelected: (_) {
                        setState(() {
                          _scheduleType = type;
                          _validationBanner = null;
                        });
                      },
                    ),
                ],
              ),
              if (_scheduleType == HabitScheduleType.custom) ...[
                const SizedBox(height: 12),
                Text('Select weekdays', style: textTheme.bodySmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                      FilterChip(
                        label: Text(DateFormatting.shortWeekdayLabel(day)),
                        selected: _selectedWeekdays.contains(day),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedWeekdays.add(day);
                            } else {
                              _selectedWeekdays.remove(day);
                            }
                            _validationBanner = null;
                          });
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Text('Schedule dates', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.play_arrow_rounded),
                      title: const Text('Start date'),
                      subtitle: Text(DateFormatting.formatShortDate(_startDate)),
                      trailing: const Icon(Icons.calendar_today_rounded, size: 18),
                      onTap: _pickStartDate,
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.flag_outlined),
                      title: const Text('End date (optional)'),
                      subtitle: Text(
                        _endDate != null
                            ? DateFormatting.formatShortDate(_endDate!)
                            : 'No end date',
                      ),
                      trailing: _endDate != null
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              tooltip: 'Clear end date',
                              onPressed: () => setState(() => _endDate = null),
                            )
                          : const Icon(Icons.calendar_today_rounded, size: 18),
                      onTap: _pickEndDate,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Reminder (optional)', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.notifications_none_rounded),
                      title: Text(
                        _reminderTime != null
                            ? DateFormatting.formatTimeOfDay(
                                _reminderTime!.hour,
                                _reminderTime!.minute,
                              )
                            : 'No reminder set',
                      ),
                      subtitle: const Text(
                        'Scheduled on active, non-paused habit days. Android '
                        'may delay alerts due to battery optimization.',
                      ),
                      trailing: _reminderTime != null
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              tooltip: 'Clear reminder',
                              onPressed: () =>
                                  setState(() => _reminderTime = null),
                            )
                          : const Icon(Icons.schedule_rounded, size: 18),
                      onTap: _pickReminderTime,
                    ),
                    if (_reminderTime != null) ...[
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Enable reminder for this habit'),
                        value: _reminderEnabled,
                        onChanged: (value) =>
                            setState(() => _reminderEnabled = value),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  _saving
                      ? 'Saving...'
                      : widget.isEditing
                      ? 'Save changes'
                      : 'Create habit',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
