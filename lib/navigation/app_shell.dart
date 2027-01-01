import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_destination.dart';
import '../providers/navigation_provider.dart';
import '../screens/habits_screen.dart';
import '../screens/home_screen.dart';
import '../screens/insights_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/tasks_screen.dart';
import '../theme/app_theme.dart';

/// Persistent Material 3 navigation shell hosting DayForge's five primary
/// sections with calm surface hierarchy and hairline top separation.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const _screens = <Widget>[
    HomeScreen(),
    HabitsScreen(),
    TasksScreen(),
    InsightsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeDestination = ref.watch(navigationProvider);
    final semantic = context.semanticColors;

    return Scaffold(
      body: IndexedStack(
        index: activeDestination.index,
        children: _screens,
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: semantic.borderSubtle, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: activeDestination.index,
          onDestinationSelected: (index) {
            ref
                .read(navigationProvider.notifier)
                .select(AppDestination.values[index]);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.repeat_rounded),
              selectedIcon: Icon(Icons.repeat_on_rounded),
              label: 'Habits',
            ),
            NavigationDestination(
              icon: Icon(Icons.task_alt_outlined),
              selectedIcon: Icon(Icons.task_alt_rounded),
              label: 'Tasks',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart_rounded),
              label: 'Insights',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
