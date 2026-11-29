import 'package:flutter/foundation.dart';

import 'dashboard_summary.dart';
import 'dashboard_trends.dart';

/// What `/dashboard/month` answers: the month shown and everything the panel draws for it,
/// but the habits and the upcoming charges.
@immutable
class DashboardMonth {
  const DashboardMonth({
    required this.month,
    required this.hasData,
    required this.summary,
    required this.trends,
  });

  /// First of the month shown: the one asked for, or the one the backend opened on (the
  /// latest month with data, today's for a user with none).
  final DateTime month;

  /// Whether the user has any transaction at all, whatever the month.
  final bool hasData;
  final DashboardSummary summary;
  final DashboardTrends trends;
}
