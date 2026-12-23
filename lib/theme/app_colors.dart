import 'package:material_ui/material_ui.dart';

/// Restrained charcoal palette with subtle green accents for dark mode,
/// paired with a clean neutral light palette.
abstract final class AppColors {
  // Dark theme tokens (charcoal + subtle green)
  static const Color darkBackground = Color(0xFF121413);
  static const Color darkSurface = Color(0xFF1A1D1B);
  static const Color darkSurfaceElevated = Color(0xFF202422);
  static const Color darkOutline = Color(0xFF2B312D);
  static const Color darkPrimary = Color(0xFF6FBF8E);
  static const Color darkOnPrimary = Color(0xFF0D2316);
  static const Color darkPrimaryContainer = Color(0xFF213529);
  static const Color darkOnPrimaryContainer = Color(0xFFC4E8D1);
  static const Color darkTextPrimary = Color(0xFFE6EAE7);
  static const Color darkTextSecondary = Color(0xFF9BA49E);

  // Light theme tokens (clean neutral + forest green accent)
  static const Color lightBackground = Color(0xFFF5F6F5);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFEEF1EF);
  static const Color lightOutline = Color(0xFFDCE1DE);
  static const Color lightPrimary = Color(0xFF2D6E4D);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightPrimaryContainer = Color(0xFFDDECE3);
  static const Color lightOnPrimaryContainer = Color(0xFF143524);
  static const Color lightTextPrimary = Color(0xFF171A18);
  static const Color lightTextSecondary = Color(0xFF5A635D);

  // Semantic accents (muted, readable on both surfaces)
  static const Color warningDark = Color(0xFFD4A75A);
  static const Color warningLight = Color(0xFF946200);
}
