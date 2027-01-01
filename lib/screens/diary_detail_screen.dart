import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/dashboard_summary.dart';
import '../models/diary_models.dart';
import '../providers/diary_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_pill.dart';
import '../widgets/inline_banner.dart';
import 'diary_editor_screen.dart';

/// Distraction-free reading view for a single personal diary entry with Edit
/// and confirmed Delete actions.
///
/// Intentionally omits share/export shortcuts to prevent accidental exposure of
/// sensitive personal reflections.
class DiaryDetailScreen extends ConsumerWidget {
  const DiaryDetailScreen({super.key, required this.entryId});

  final int entryId;

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    DiaryEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete diary entry?'),
        content: const Text(
          'This permanently deletes the entry from your encrypted local '
          'database. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(diaryControllerProvider).deleteEntry(entry.id);
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entryAsync = ref.watch(diaryEntryDetailProvider(entryId));

    return entryAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Diary entry')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Diary entry')),
        body: const Padding(
          padding: AppSpacing.pagePadding,
          child: InlineBanner(
            message: 'Unable to load diary entry.',
            tone: InlineBannerTone.error,
          ),
        ),
      ),
      data: (entry) {
        if (entry == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Diary entry')),
            body: const Center(child: Text('Entry no longer exists.')),
          );
        }

        final semantic = context.semanticColors;
        final textTheme = Theme.of(context).textTheme;
        final createdDate = DateFormatting.formatShortDate(entry.createdAt);
        final createdTime = DateFormatting.formatTimeOfDay(
          entry.createdAt.hour,
          entry.createdAt.minute,
        );
        final updatedDate = DateFormatting.formatShortDate(entry.updatedAt);
        final updatedTime = DateFormatting.formatTimeOfDay(
          entry.updatedAt.hour,
          entry.updatedAt.minute,
        );

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: 'Edit entry',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DiaryEditorScreen(existing: entry),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Delete entry',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: semantic.error,
                ),
                onPressed: () => _confirmDelete(context, ref, entry),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: [
                Text(entry.title, style: textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (entry.mood != null)
                      AppPill.neutral(
                        context: context,
                        label: '${entry.mood!.emoji} ${entry.mood!.label}',
                      ),
                    AppPill.neutral(
                      context: context,
                      label:
                          '${entry.wordCount} ${entry.wordCount == 1 ? 'word' : 'words'}',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Created $createdDate at $createdTime',
                  style: textTheme.bodySmall,
                ),
                if (entry.isEdited) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Last edited $updatedDate at $updatedTime',
                    style: textTheme.labelSmall,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                const Divider(),
                const SizedBox(height: AppSpacing.lg),
                if (entry.content.trim().isEmpty)
                  Text(
                    'No body text written for this entry.',
                    style: textTheme.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Text(
                    entry.content,
                    style: textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 1.65,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
