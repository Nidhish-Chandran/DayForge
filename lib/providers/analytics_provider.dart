import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/analytics_models.dart';
import '../repositories/analytics_repository.dart';
import 'dashboard_provider.dart';
import 'database_provider.dart';

/// Selected preset range on the Insights screen.
class AnalyticsRangePresetNotifier extends Notifier<AnalyticsRangePreset> {
  @override
  AnalyticsRangePreset build() => AnalyticsRangePreset.last7Days;

  void select(AnalyticsRangePreset preset) {
    state = preset;
  }
}

final analyticsRangePresetProvider =
    NotifierProvider<AnalyticsRangePresetNotifier, AnalyticsRangePreset>(
      AnalyticsRangePresetNotifier.new,
    );

/// Custom range chosen via date-range picker when preset is `custom`.
class AnalyticsCustomRangeNotifier extends Notifier<AnalyticsDateRange?> {
  @override
  AnalyticsDateRange? build() => null;

  void setRange(AnalyticsDateRange range) {
    state = range;
  }
}

final analyticsCustomRangeProvider =
    NotifierProvider<AnalyticsCustomRangeNotifier, AnalyticsDateRange?>(
      AnalyticsCustomRangeNotifier.new,
    );

/// Resolved active [AnalyticsDateRange].
final analyticsDateRangeProvider = Provider<AnalyticsDateRange>((ref) {
  final preset = ref.watch(analyticsRangePresetProvider);
  final custom = ref.watch(analyticsCustomRangeProvider);
  final today = ref.watch(currentDateProvider);
  return AnalyticsDateRange.resolvePreset(
    preset: preset,
    today: today,
    customRange: custom,
  );
});

/// Read-only analytics repository provider (overridable in browser preview).
final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return AnalyticsRepository(ref.watch(appDatabaseProvider));
});

/// Reactive full analytics snapshot reacting to DB changes and range changes.
final insightsSnapshotProvider = StreamProvider<InsightsSnapshot>((ref) {
  final range = ref.watch(analyticsDateRangeProvider);
  final today = ref.watch(currentDateProvider);
  return ref
      .watch(analyticsRepositoryProvider)
      .watchInsights(range: range, today: today);
});
