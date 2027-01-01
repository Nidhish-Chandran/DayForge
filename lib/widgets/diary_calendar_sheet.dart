import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/diary_models.dart';
import '../theme/app_theme.dart';

/// Opens a calm local calendar modal showing which dates hold diary entries so
/// users can jump directly to a specific day's reflections.
Future<DateTime?> showDiaryCalendarSheet({
  required BuildContext context,
  required List<DiaryEntry> allEntries,
  required DateTime today,
  DateTime? selectedDate,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _DiaryCalendarSheetBody(
      allEntries: allEntries,
      today: today,
      selectedDate: selectedDate,
    ),
  );
}

class _DiaryCalendarSheetBody extends StatefulWidget {
  const _DiaryCalendarSheetBody({
    required this.allEntries,
    required this.today,
    this.selectedDate,
  });

  final List<DiaryEntry> allEntries;
  final DateTime today;
  final DateTime? selectedDate;

  @override
  State<_DiaryCalendarSheetBody> createState() =>
      _DiaryCalendarSheetBodyState();
}

class _DiaryCalendarSheetBodyState extends State<_DiaryCalendarSheetBody> {
  late DateTime _visibleMonth;
  late final Map<String, int> _countsByIso;

  @override
  void initState() {
    super.initState();
    final anchor = widget.selectedDate ?? widget.today;
    _visibleMonth = DateTime(anchor.year, anchor.month, 1);
    _countsByIso = <String, int>{};
    for (final entry in widget.allEntries) {
      final iso = DateFormatting.toIsoDate(entry.createdAt);
      _countsByIso[iso] = (_countsByIso[iso] ?? 0) + 1;
    }
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + delta,
        1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final firstDay = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    final leadingBlanks = firstDay.weekday - DateTime.monday;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final todayIso = DateFormatting.toIsoDate(widget.today);
    final selectedIso = widget.selectedDate != null
        ? DateFormatting.toIsoDate(widget.selectedDate!)
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xxs,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Jump to date',
                  style: textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded),
                visualDensity: VisualDensity.compact,
              ),
              Text(
                DateFormatting.formatMonthYear(_visibleMonth),
                style: textTheme.labelLarge,
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right_rounded),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Center(
                    child: Text(label, style: textTheme.labelSmall),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemBuilder: (context, index) {
              final dayNumber = index - leadingBlanks + 1;
              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(
                _visibleMonth.year,
                _visibleMonth.month,
                dayNumber,
              );
              final iso = DateFormatting.toIsoDate(date);
              final count = _countsByIso[iso] ?? 0;
              final isSelected = iso == selectedIso;
              final isToday = iso == todayIso;

              return InkWell(
                borderRadius: AppRadii.badge,
                onTap: () => Navigator.of(context).pop(date),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? scheme.primary
                        : count > 0
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerLow,
                    borderRadius: AppRadii.badge,
                    border: Border.all(
                      color: isToday
                          ? scheme.primary
                          : context.semanticColors.borderSubtle,
                      width: isToday ? 1.6 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNumber',
                        style: textTheme.labelMedium?.copyWith(
                          color: isSelected
                              ? scheme.onPrimary
                              : count > 0
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                          fontWeight: isToday || count > 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (count > 0 && !isSelected)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Highlighted dates contain saved diary entries on this device.',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
