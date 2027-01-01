import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_destination.dart';
import '../models/dashboard_summary.dart';
import '../models/diary_models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/diary_providers.dart';
import '../providers/navigation_provider.dart';
import '../providers/security_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_pill.dart';
import '../widgets/diary_calendar_sheet.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/grouped_card.dart';
import '../widgets/inline_banner.dart';
import '../widgets/section_header.dart';
import 'diary_detail_screen.dart';
import 'diary_editor_screen.dart';

/// Dedicated "My Diary" screen providing a calm, private, offline-first journal
/// with local search, date separators, mood indicators, and encryption status.
class DiaryHomeScreen extends ConsumerStatefulWidget {
  const DiaryHomeScreen({super.key});

  @override
  ConsumerState<DiaryHomeScreen> createState() => _DiaryHomeScreenState();
}

class _DiaryHomeScreenState extends ConsumerState<DiaryHomeScreen> {
  final _searchController = TextEditingController();
  DateTime? _selectedCalendarDate;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCalendarPicker(
    List<DiaryEntry> entries,
    DateTime today,
  ) async {
    final picked = await showDiaryCalendarSheet(
      context: context,
      allEntries: entries,
      today: today,
      selectedDate: _selectedCalendarDate,
    );
    if (picked != null && mounted) {
      setState(() => _selectedCalendarDate = DateFormatting.dateOnly(picked));
    }
  }

  void _openEditor() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DiaryEditorScreen()),
    );
  }

  void _openDetail(DiaryEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DiaryDetailScreen(entryId: entry.id),
      ),
    );
  }

  void _openSettings() {
    ref.read(navigationProvider.notifier).select(AppDestination.settings);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(currentDateProvider);
    final query = ref.watch(diarySearchQueryProvider);
    final entriesAsync = ref.watch(diaryEntriesProvider);
    final lockState = ref.watch(appLockControllerProvider);
    final encryption = ref.watch(databaseEncryptionStatusProvider).value;

    final semantic = context.semanticColors;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isEncrypted = encryption?.isDatabaseEncrypted ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Diary'),
        actions: [
          IconButton(
            tooltip: 'Calendar navigation',
            icon: Icon(
              _selectedCalendarDate != null
                  ? Icons.calendar_month_rounded
                  : Icons.calendar_today_outlined,
            ),
            onPressed: () => _openCalendarPicker(
              entriesAsync.value ?? const <DiaryEntry>[],
              today,
            ),
          ),
          if (isEncrypted)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Center(
                child: AppPill(
                  label: 'Encrypted',
                  icon: Icons.lock_outline_rounded,
                  foreground: semantic.success,
                  background: semantic.successContainer,
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openEditor,
        icon: const Icon(Icons.edit_outlined),
        label: const Text('New entry'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xxs,
            AppSpacing.md,
            96,
          ),
          children: [
            Text(
              'A quiet, private space for your thoughts — stored strictly on '
              'this device.',
              style: textTheme.bodySmall,
            ),
            if (lockState.isInitialized && !lockState.config.pinEnabled) ...[
              const SizedBox(height: AppSpacing.sm),
              InkWell(
                onTap: _openSettings,
                borderRadius: AppRadii.control,
                child: const InlineBanner(
                  message:
                      'PIN lock is off. Tap to enable PIN & biometric lock in '
                      'Settings for stronger diary privacy.',
                  tone: InlineBannerTone.warning,
                  icon: Icons.shield_outlined,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),

            // Local-only search input
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) =>
                  ref.read(diarySearchQueryProvider.notifier).setQuery(value),
              decoration: InputDecoration(
                hintText: 'Search titles and entries…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(diarySearchQueryProvider.notifier).clear();
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            entriesAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => const InlineBanner(
                message: 'Unable to load diary entries from local storage.',
                tone: InlineBannerTone.error,
              ),
              data: (entries) {
                final filteredEntries = _selectedCalendarDate == null
                    ? entries
                    : entries
                          .where(
                            (e) => DateFormatting.isSameDay(
                              e.createdAt,
                              _selectedCalendarDate!,
                            ),
                          )
                          .toList();

                if (filteredEntries.isEmpty) {
                  if (_selectedCalendarDate != null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ActiveDateFilterChip(
                          date: _selectedCalendarDate!,
                          onClear: () =>
                              setState(() => _selectedCalendarDate = null),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        EmptyStateView(
                          icon: Icons.calendar_today_outlined,
                          title: 'No entries on this date',
                          description:
                              'Pick another date on the calendar or capture a '
                              'new reflection anytime.',
                          actionLabel: 'Write entry',
                          onAction: _openEditor,
                        ),
                      ],
                    );
                  }
                  if (query.trim().isNotEmpty) {
                    return EmptyStateView(
                      icon: Icons.search_off_rounded,
                      title: 'No matching entries',
                      description:
                          'Try a different word or clear your search filter.',
                    );
                  }
                  return EmptyStateView(
                    icon: Icons.menu_book_rounded,
                    title: 'Your diary is empty',
                    description:
                        'Capture reflections, feelings, or daily moments by '
                        'typing or offline voice dictation. Nothing ever leaves '
                        'this device.',
                    actionLabel: 'Write first entry',
                    onAction: _openEditor,
                  );
                }

                final grouped = _groupByDate(filteredEntries, today);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_selectedCalendarDate != null) ...[
                      _ActiveDateFilterChip(
                        date: _selectedCalendarDate!,
                        onClear: () =>
                            setState(() => _selectedCalendarDate = null),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    for (var i = 0; i < grouped.length; i++) ...[
                      SectionHeader(title: grouped[i].label),
                      const SizedBox(height: AppSpacing.xs),
                      GroupedCard(
                        children: [
                          for (final entry in grouped[i].entries)
                            _DiaryEntryTile(
                              entry: entry,
                              onTap: () => _openDetail(entry),
                              accentColor: colorScheme.primary,
                            ),
                        ],
                      ),
                      if (i < grouped.length - 1)
                        const SizedBox(height: AppSpacing.lg),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  List<_DiaryDateGroup> _groupByDate(
    List<DiaryEntry> entries,
    DateTime today,
  ) {
    final yesterday = DateFormatting.addDays(today, -1);
    final groups = <_DiaryDateGroup>[];
    String? activeKey;

    for (final entry in entries) {
      final entryDay = DateFormatting.dateOnly(entry.createdAt);
      final key = DateFormatting.toIsoDate(entryDay);
      if (key != activeKey) {
        final label = DateFormatting.isSameDay(entryDay, today)
            ? 'Today'
            : DateFormatting.isSameDay(entryDay, yesterday)
            ? 'Yesterday'
            : DateFormatting.formatHeaderDate(entryDay);
        groups.add(_DiaryDateGroup(label: label, entries: [entry]));
        activeKey = key;
      } else {
        groups.last.entries.add(entry);
      }
    }
    return groups;
  }
}

class _ActiveDateFilterChip extends StatelessWidget {
  const _ActiveDateFilterChip({
    required this.date,
    required this.onClear,
  });

  final DateTime date;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return InputChip(
      avatar: const Icon(Icons.calendar_today_rounded, size: 15),
      label: Text(DateFormatting.formatShortDate(date)),
      onDeleted: onClear,
      deleteButtonTooltipMessage: 'Show all dates',
    );
  }
}

class _DiaryDateGroup {
  _DiaryDateGroup({required this.label, required this.entries});

  final String label;
  final List<DiaryEntry> entries;
}

class _DiaryEntryTile extends StatelessWidget {
  const _DiaryEntryTile({
    required this.entry,
    required this.onTap,
    required this.accentColor,
  });

  final DiaryEntry entry;
  final VoidCallback onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final timeLabel = DateFormatting.formatTimeOfDay(
      entry.createdAt.hour,
      entry.createdAt.minute,
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        timeLabel,
                        style: textTheme.labelSmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    entry.preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall,
                  ),
                  if (entry.mood != null || entry.isEdited) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (entry.mood != null)
                          AppPill.neutral(
                            context: context,
                            label: '${entry.mood!.emoji} ${entry.mood!.label}',
                          ),
                        if (entry.isEdited)
                          Text('Edited', style: textTheme.labelSmall),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.chevron_right_rounded,
                size: AppIconSizes.sm,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
