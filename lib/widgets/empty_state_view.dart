import 'package:material_ui/material_ui.dart';

/// Restrained empty-state panel used when no records exist or a module is
/// awaiting its dedicated milestone.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.footnote,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 22, color: colorScheme.primary),
            ),
            const SizedBox(height: 14),
            Text(title, style: textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(description, style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            )),
            if (footnote != null) ...[
              const SizedBox(height: 12),
              Divider(color: colorScheme.outlineVariant),
              const SizedBox(height: 10),
              Text(footnote!, style: textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
