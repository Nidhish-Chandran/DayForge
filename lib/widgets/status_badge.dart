import 'package:material_ui/material_ui.dart';

import '../models/security_status.dart';

/// Subtle pill badge used for truthful feature and security states.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.state});

  final SecurityCapabilityState state;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (state) {
      SecurityCapabilityState.active => (
        colorScheme.primaryContainer,
        colorScheme.onPrimaryContainer,
      ),
      SecurityCapabilityState.ready => (
        colorScheme.surfaceContainerHigh,
        colorScheme.onSurface,
      ),
      SecurityCapabilityState.planned => (
        colorScheme.surfaceContainer,
        colorScheme.onSurfaceVariant,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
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
