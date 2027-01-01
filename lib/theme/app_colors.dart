import 'package:material_ui/material_ui.dart';

/// DayForge color tokens inspired by the forge-and-flame brand mark.
///
/// Warm amber/orange is reserved for primary actions, active navigation states,
/// and meaningful emphasis — not applied to every component.
abstract final class AppColors {
  // Brand accents
  static const Color forgeAmber = Color(0xFFF5A623);
  static const Color forgeAmberLight = Color(0xFFB45309);

  // Dark theme tokens
  static const Color darkBackground = Color(0xFF10161F);
  static const Color darkSurfaceLowest = Color(0xFF0C1118);
  static const Color darkSurfaceLow = Color(0xFF171E29);
  static const Color darkSurface = Color(0xFF202936);
  static const Color darkSurfaceElevated = Color(0xFF263140);
  static const Color darkSurfaceHigh = Color(0xFF2D3A4B);
  static const Color darkSurfaceHighest = Color(0xFF354458);
  static const Color darkOutline = Color(0xFF324052);
  static const Color darkOutlineSubtle = Color(0xFF273242);
  static const Color darkPrimary = forgeAmber;
  static const Color darkOnPrimary = Color(0xFF10161F);
  static const Color darkPrimaryContainer = Color(0xFF3A2C16);
  static const Color darkOnPrimaryContainer = Color(0xFFFBD38D);
  static const Color darkSecondary = Color(0xFF94A3B8);
  static const Color darkOnSecondary = Color(0xFF10161F);
  static const Color darkSecondaryContainer = Color(0xFF283445);
  static const Color darkOnSecondaryContainer = Color(0xFFDCE4EE);
  static const Color darkTextPrimary = Color(0xFFE8EDF3);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkDisabled = Color(0xFF627083);

  // Light theme tokens (warm off-white + clean white + deep navy)
  static const Color lightBackground = Color(0xFFF7F5F1);
  static const Color lightSurfaceLowest = Color(0xFFFFFFFF);
  static const Color lightSurfaceLow = Color(0xFFFCFBF9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFF1EEE8);
  static const Color lightSurfaceHigh = Color(0xFFEAE5DC);
  static const Color lightSurfaceHighest = Color(0xFFE2DCD1);
  static const Color lightOutline = Color(0xFFD9D4CA);
  static const Color lightOutlineSubtle = Color(0xFFE8E4DC);
  static const Color lightPrimary = forgeAmberLight;
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightPrimaryContainer = Color(0xFFFCEBD2);
  static const Color lightOnPrimaryContainer = Color(0xFF5C2A03);
  static const Color lightSecondary = Color(0xFF475569);
  static const Color lightOnSecondary = Color(0xFFFFFFFF);
  static const Color lightSecondaryContainer = Color(0xFFE6EBF0);
  static const Color lightOnSecondaryContainer = Color(0xFF1E293B);
  static const Color lightTextPrimary = Color(0xFF142030);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightDisabled = Color(0xFF98A1AD);

  // Semantic accents (WCAG-readable on their respective surfaces)
  static const Color successDark = Color(0xFF4CC38A);
  static const Color successContainerDark = Color(0xFF183528);
  static const Color onSuccessContainerDark = Color(0xFFB8ECD0);
  static const Color successLight = Color(0xFF1B7A4B);
  static const Color successContainerLight = Color(0xFFDCF2E6);
  static const Color onSuccessContainerLight = Color(0xFF0F462B);

  static const Color warningDark = Color(0xFFF0B44C);
  static const Color warningContainerDark = Color(0xFF3B2E17);
  static const Color onWarningContainerDark = Color(0xFFFCE1A6);
  static const Color warningLight = Color(0xFF9A5B04);
  static const Color warningContainerLight = Color(0xFFFBEED2);
  static const Color onWarningContainerLight = Color(0xFF5A3300);

  static const Color errorDark = Color(0xFFF28B82);
  static const Color errorContainerDark = Color(0xFF3D1F21);
  static const Color onErrorContainerDark = Color(0xFFFCD4D0);
  static const Color errorLight = Color(0xFFB42318);
  static const Color errorContainerLight = Color(0xFFFDE4E1);
  static const Color onErrorContainerLight = Color(0xFF6F160E);

  static const Color infoDark = Color(0xFF73B3F5);
  static const Color infoContainerDark = Color(0xFF192D44);
  static const Color onInfoContainerDark = Color(0xFFCAE4FC);
  static const Color infoLight = Color(0xFF1D5FA7);
  static const Color infoContainerLight = Color(0xFFDFEBFB);
  static const Color onInfoContainerLight = Color(0xFF103A68);
}

/// Semantic color extension attached to both light and dark [ThemeData] so
/// screens can express status, borders, and disabled states consistently.
@immutable
class DayForgeSemanticColors extends ThemeExtension<DayForgeSemanticColors> {
  const DayForgeSemanticColors({
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.info,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.border,
    required this.borderSubtle,
    required this.disabled,
  });

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color info;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color border;
  final Color borderSubtle;
  final Color disabled;

  static const DayForgeSemanticColors light = DayForgeSemanticColors(
    success: AppColors.successLight,
    successContainer: AppColors.successContainerLight,
    onSuccessContainer: AppColors.onSuccessContainerLight,
    warning: AppColors.warningLight,
    warningContainer: AppColors.warningContainerLight,
    onWarningContainer: AppColors.onWarningContainerLight,
    error: AppColors.errorLight,
    errorContainer: AppColors.errorContainerLight,
    onErrorContainer: AppColors.onErrorContainerLight,
    info: AppColors.infoLight,
    infoContainer: AppColors.infoContainerLight,
    onInfoContainer: AppColors.onInfoContainerLight,
    border: AppColors.lightOutline,
    borderSubtle: AppColors.lightOutlineSubtle,
    disabled: AppColors.lightDisabled,
  );

  static const DayForgeSemanticColors dark = DayForgeSemanticColors(
    success: AppColors.successDark,
    successContainer: AppColors.successContainerDark,
    onSuccessContainer: AppColors.onSuccessContainerDark,
    warning: AppColors.warningDark,
    warningContainer: AppColors.warningContainerDark,
    onWarningContainer: AppColors.onWarningContainerDark,
    error: AppColors.errorDark,
    errorContainer: AppColors.errorContainerDark,
    onErrorContainer: AppColors.onErrorContainerDark,
    info: AppColors.infoDark,
    infoContainer: AppColors.infoContainerDark,
    onInfoContainer: AppColors.onInfoContainerDark,
    border: AppColors.darkOutline,
    borderSubtle: AppColors.darkOutlineSubtle,
    disabled: AppColors.darkDisabled,
  );

  @override
  DayForgeSemanticColors copyWith({
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? error,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? info,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? border,
    Color? borderSubtle,
    Color? disabled,
  }) {
    return DayForgeSemanticColors(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      disabled: disabled ?? this.disabled,
    );
  }

  @override
  DayForgeSemanticColors lerp(
    covariant ThemeExtension<DayForgeSemanticColors>? other,
    double t,
  ) {
    if (other is! DayForgeSemanticColors) return this;
    return DayForgeSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer:
          Color.lerp(onErrorContainer, other.onErrorContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      onInfoContainer: Color.lerp(onInfoContainer, other.onInfoContainer, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      disabled: Color.lerp(disabled, other.disabled, t)!,
    );
  }
}

extension DayForgeThemeContext on BuildContext {
  /// Convenience accessor for DayForge's semantic color tokens.
  DayForgeSemanticColors get semanticColors =>
      Theme.of(this).extension<DayForgeSemanticColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? DayForgeSemanticColors.dark
          : DayForgeSemanticColors.light);
}
