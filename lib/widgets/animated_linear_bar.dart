import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Smooth, accessible rounded horizontal progress bar honoring reduced motion.
class AnimatedLinearBar extends StatelessWidget {
  const AnimatedLinearBar({
    super.key,
    required this.value,
    this.height = 6,
    this.color,
    this.trackColor,
  });

  final double value;
  final double height;
  final Color? color;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final target = value.clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: target, end: target),
        duration: disableAnimations ? Duration.zero : AppMotion.standard,
        curve: Curves.easeOutCubic,
        builder: (context, animatedValue, _) {
          return LinearProgressIndicator(
            value: animatedValue,
            minHeight: height,
            backgroundColor: trackColor ?? scheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color ?? scheme.primary),
          );
        },
      ),
    );
  }
}
