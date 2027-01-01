import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Semantic tone for [InlineBanner].
enum InlineBannerTone { info, warning, error, success }

/// Calm, token-based inline status banner used across forms and detail views.
class InlineBanner extends StatelessWidget {
  const InlineBanner({
    super.key,
    required this.message,
    this.tone = InlineBannerTone.info,
    this.icon,
  });

  final String message;
  final InlineBannerTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    final (background, foreground, defaultIcon) = switch (tone) {
      InlineBannerTone.info => (
        semantic.infoContainer,
        semantic.info,
        Icons.info_outline_rounded,
      ),
      InlineBannerTone.warning => (
        semantic.warningContainer,
        semantic.warning,
        Icons.pause_circle_outline_rounded,
      ),
      InlineBannerTone.error => (
        semantic.errorContainer,
        semantic.error,
        Icons.error_outline_rounded,
      ),
      InlineBannerTone.success => (
        semantic.successContainer,
        semantic.success,
        Icons.check_circle_outline_rounded,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.control,
        border: Border.all(color: foreground.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? defaultIcon, size: AppIconSizes.sm, color: foreground),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
