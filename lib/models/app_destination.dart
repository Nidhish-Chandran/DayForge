/// Primary top-level destinations for the bottom navigation bar.
enum AppDestination {
  home(label: 'Home'),
  habits(label: 'Habits'),
  tasks(label: 'Tasks'),
  insights(label: 'Insights'),
  settings(label: 'Settings');

  const AppDestination({required this.label});

  final String label;
}
