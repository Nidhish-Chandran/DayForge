import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Compact pill badge shared across habit rows, task rows, and detail headers.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
    this.borderColor,
  });

  /// Calm neutral pill suitable for categories and secondary metadata.
  factory AppPill.neutral({
    Key? key,
    required BuildContext context,
    required String label,
    IconData? icon,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return AppPill(
      key: key,
      label: label,
      icon: icon,
      foreground: scheme.onSurfaceVariant,
      background: scheme.surfaceContainer,
    );
  }

  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.badge,
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
