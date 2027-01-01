import 'package:material_ui/material_ui.dart';

import '../models/security_status.dart';
import '../theme/app_theme.dart';

/// Subtle pill badge used for truthful feature and security states.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.state});

  final SecurityCapabilityState state;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final (background, foreground, border) = switch (state) {
      SecurityCapabilityState.active => (
        semantic.successContainer,
        semantic.success,
        semantic.success.withValues(alpha: 0.25),
      ),
      SecurityCapabilityState.ready => (
        colorScheme.surfaceContainerHigh,
        colorScheme.onSurface,
        semantic.borderSubtle,
      ),
      SecurityCapabilityState.unavailable => (
        colorScheme.surfaceContainer,
        colorScheme.onSurfaceVariant,
        semantic.borderSubtle,
      ),
      SecurityCapabilityState.planned => (
        colorScheme.surfaceContainer,
        colorScheme.onSurfaceVariant,
        semantic.borderSubtle,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.badge,
        border: Border.all(color: border),
      ),
      child: Text(
        state.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
