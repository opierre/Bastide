import 'package:flutter/foundation.dart';

/// One month on the savings chart.
@immutable
class SavingsPoint {
  const SavingsPoint({
    required this.month,
    required this.savedMinor,
    this.inProgress = false,
  });

  /// First of the month.
  final DateTime month;

  /// What the month put aside — its own net, not a running total. Negative when it spent
  /// more than it earned.
  final int savedMinor;

  /// Whether this is the month in progress on the server's clock. Its figure is not yet a
  /// fact, so the chart hatches it.
  final bool inProgress;
}

/// The dashboard's savings series, as the backend builds it.
///
/// The window ends on the month selected on the dashboard, so paging the month picker back
/// shows the year leading up to that month.
@immutable
class DashboardTrends {
  const DashboardTrends({
    required this.savingsSeries,
    required this.averageSavedMinor,
    required this.monthsCounted,
    required this.currency,
  });

  /// The 12 months ending with the selected one, oldest first.
  final List<SavingsPoint> savingsSeries;

  /// What the window's months put aside on average — the savings card's headline and the
  /// chart's dotted reference line. Computed by the backend, rounded to the minor unit.
  final int averageSavedMinor;

  /// How many months [averageSavedMinor] covers: 12, fewer for a user whose data starts
  /// inside the window.
  final int monthsCounted;
  final String currency;

  /// The indexes in [savingsSeries] of the month in progress: one when the window includes
  /// it, none when it ends before it.
  Set<int> get inProgress => {
    for (var i = 0; i < savingsSeries.length; i++)
      if (savingsSeries[i].inProgress) i,
  };
}
