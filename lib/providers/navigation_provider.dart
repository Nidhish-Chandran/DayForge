import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_destination.dart';

/// Tracks the active bottom-navigation tab.
class NavigationNotifier extends Notifier<AppDestination> {
  @override
  AppDestination build() => AppDestination.home;

  void select(AppDestination destination) {
    state = destination;
  }
}

final navigationProvider = NotifierProvider<NavigationNotifier, AppDestination>(
  NavigationNotifier.new,
);
