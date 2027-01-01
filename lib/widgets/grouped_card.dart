import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Unified surface container hosting hairline-divided rows and an optional
/// footer action link. Keeps screens calm by avoiding stacked nested cards.
class GroupedCard extends StatelessWidget {
  const GroupedCard({
    super.key,
    required this.children,
    this.footerLabel,
    this.onFooterTap,
    this.color,
  });

  final List<Widget> children;
  final String? footerLabel;
  final VoidCallback? onFooterTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) const Divider(),
          ],
          if (footerLabel != null && onFooterTap != null) ...[
            const Divider(),
            InkWell(
              onTap: onFooterTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      footerLabel!,
                      style: textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: AppIconSizes.xs,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
