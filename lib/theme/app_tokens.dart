import 'package:material_ui/material_ui.dart';

/// Centralized spacing scale for consistent rhythm across all DayForge screens.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  static const EdgeInsets pagePadding = EdgeInsets.fromLTRB(md, xs, md, xl);
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
  static const EdgeInsets compactCardPadding = EdgeInsets.all(sm);
}

/// Centralized corner radius tokens matching DayForge's geometric forge identity.
abstract final class AppRadii {
  static const double xs = 8;
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;

  static const BorderRadius badge = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius control = BorderRadius.all(Radius.circular(md));
  static const BorderRadius card = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius dialog = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius sheet = BorderRadius.vertical(
    top: Radius.circular(xl),
  );
}

/// Consistent icon sizing tokens across navigation, cards, and empty states.
abstract final class AppIconSizes {
  static const double xs = 16;
  static const double sm = 18;
  static const double md = 20;
  static const double nav = 22;
  static const double lg = 24;
  static const double hero = 36;
}

/// Subtle elevation scale (restrained depth, avoiding heavy drop shadows).
abstract final class AppElevation {
  static const double none = 0;
  static const double subtle = 1;
  static const double floating = 2;
  static const double modal = 4;
}

/// Standard motion durations for crisp, restrained state transitions.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration standard = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 320);
}
