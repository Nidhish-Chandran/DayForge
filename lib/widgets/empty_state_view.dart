import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Calm empty-state card with an optional direct call-to-action button.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.footnote,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? footnote;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: AppRadii.control,
              ),
              child: Icon(
                icon,
                size: AppIconSizes.md,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(title, style: textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              description,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton.tonalIcon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded, size: AppIconSizes.sm),
                label: Text(actionLabel!),
              ),
            ],
            if (footnote != null) ...[
              const SizedBox(height: AppSpacing.sm),
              const Divider(),
              const SizedBox(height: AppSpacing.xs),
              Text(footnote!, style: textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
