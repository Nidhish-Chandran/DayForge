import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Smooth, accessible circular progress ring honoring `disableAnimations`.
class AnimatedProgressRing extends StatelessWidget {
  const AnimatedProgressRing({
    super.key,
    required this.value,
    this.size = 76,
    this.strokeWidth = 7,
    this.color,
    this.trackColor,
    this.centerLabel,
    this.centerSubtitle,
    this.semanticsLabel,
  });

  final double value;
  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? trackColor;
  final String? centerLabel;
  final String? centerSubtitle;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final target = value.clamp(0.0, 1.0);
    final activeColor = color ?? scheme.primary;
    final bgColor = trackColor ?? scheme.surfaceContainerHighest;

    return Semantics(
      label: semanticsLabel,
      value: centerLabel,
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: target, end: target),
          duration: disableAnimations ? Duration.zero : AppMotion.slow,
          curve: Curves.easeOutCubic,
          builder: (context, animatedValue, _) {
            return Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: size,
                  height: size,
                  child: CircularProgressIndicator(
                    value: animatedValue,
                    strokeWidth: strokeWidth,
                    strokeCap: StrokeCap.round,
                    backgroundColor: bgColor,
                    valueColor: AlwaysStoppedAnimation<Color>(activeColor),
                  ),
                ),
                if (centerLabel != null)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerLabel!,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (centerSubtitle != null)
                        Text(
                          centerSubtitle!,
                          style: textTheme.labelSmall?.copyWith(fontSize: 10),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
