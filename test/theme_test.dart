import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dayforge/theme/app_theme.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = math.max(a.computeLuminance(), b.computeLuminance());
  final l2 = math.min(a.computeLuminance(), b.computeLuminance());
  return (l1 + 0.05) / (l2 + 0.05);
}

void main() {
  test('dark theme matches required DayForge forge palette and WCAG AA contrast', () {
    final theme = AppTheme.dark();
    final scheme = theme.colorScheme;
    final semantic = theme.extension<DayForgeSemanticColors>();

    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF10161F));
    expect(scheme.surface, const Color(0xFF202936));
    expect(scheme.primary, const Color(0xFFF5A623));
    expect(scheme.onSurface, const Color(0xFFE8EDF3));
    expect(semantic, isNotNull);

    // WCAG AA >= 4.5:1 checks
    expect(_contrastRatio(scheme.onSurface, theme.scaffoldBackgroundColor), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onSurface, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onSurfaceVariant, theme.scaffoldBackgroundColor), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onSurfaceVariant, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onPrimary, scheme.primary), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic!.success, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic.warning, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic.error, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic.info, scheme.surface), greaterThanOrEqualTo(4.5));
  });

  test('light theme provides warm off-white palette and WCAG AA contrast', () {
    final theme = AppTheme.light();
    final scheme = theme.colorScheme;
    final semantic = theme.extension<DayForgeSemanticColors>();

    expect(theme.brightness, Brightness.light);
    expect(scheme.surface, const Color(0xFFFFFFFF));
    expect(theme.scaffoldBackgroundColor, AppColors.lightBackground);
    expect(semantic, isNotNull);

    // WCAG AA >= 4.5:1 checks
    expect(_contrastRatio(scheme.onSurface, theme.scaffoldBackgroundColor), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onSurface, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onSurfaceVariant, theme.scaffoldBackgroundColor), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onSurfaceVariant, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(scheme.onPrimary, scheme.primary), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic!.success, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic.warning, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic.error, scheme.surface), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(semantic.info, scheme.surface), greaterThanOrEqualTo(4.5));
  });

  testWidgets('semantic color extension resolves and lerps cleanly', (tester) async {
    final lerped = DayForgeSemanticColors.light.lerp(
      DayForgeSemanticColors.dark,
      0.5,
    );
    expect(lerped.border, isNot(equals(DayForgeSemanticColors.light.border)));
    expect(lerped.border, isNot(equals(DayForgeSemanticColors.dark.border)));

    late DayForgeSemanticColors resolved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        home: Builder(
          builder: (context) {
            resolved = context.semanticColors;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(resolved.success, AppColors.successDark);
  });
}
