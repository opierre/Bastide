import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import 'package:bastide/features/dashboard/domain/upcoming_charges.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:intl/intl.dart';

import 'fake_api.dart';
import 'goals_api.dart';
import 'transactions_api.dart' show categoryJson;

final _month = DateFormat('yyyy-MM');

/// A [DashboardState] as `GET /dashboard/month` sends it.
Map<String, dynamic> dashboardStateJson(DashboardState state) {
  final summary = state.summary;
  return {
    'month': _month.format(state.month),
    'has_data': state.hasTransactions,
    'summary': {
      'income_minor': summary.incomeMinor,
      'expense_minor': summary.expenseMinor,
      'net_minor': summary.netMinor,
      'savings_rate': summary.savingsRate,
      'income_delta_pct': summary.incomeDeltaPct,
      'expense_delta_pct': summary.expenseDeltaPct,
      'net_delta_pct': summary.netDeltaPct,
      'savings_rate_delta_pct': summary.savingsRateDeltaPct,
      'savings_rate_goal_percent': (summary.savingsRateGoal * 100).round(),
      'by_category': [
        for (final category in summary.byCategory)
          {
            'category_id': category.categoryId,
            'name': category.name,
            'hue': category.hue,
            'amount_minor': category.amountMinor,
            'pct': category.pct,
          },
      ],
      'currency': summary.currency,
    },
    'savings': {
      'series': [
        for (final point in state.trends.savingsSeries)
          {
            'month': _month.format(point.month),
            'saved_minor': point.savedMinor,
            'in_progress': point.inProgress,
          },
      ],
      'average_minor': state.trends.averageSavedMinor,
      'months_counted': state.trends.monthsCounted,
    },
    'currency': state.trends.currency,
  };
}

/// [DashboardHabits] as `GET /dashboard/habits` sends them.
Map<String, dynamic> habitsJson(DashboardHabits habits) => {
  'month': _month.format(habits.month),
  'days_elapsed': habits.daysElapsed,
  'months_counted': habits.monthsCounted,
  'rows': [
    for (final row in habits.rows)
      {
        'category_id': row.categoryId,
        'name': row.name,
        'hue': row.hue,
        'amount_minor': row.amountMinor,
        'average_minor': row.averageMinor,
        'gap_minor': row.gapMinor,
      },
  ],
  'total_gap_minor': habits.totalGapMinor,
  'currency': habits.currency,
};

Map<String, Object?> _logo(UpcomingRow row) => {
  'logo_rule_id': row.logo?.ruleId,
  'logo_updated_at': row.logo?.updatedAt.toIso8601String(),
};

/// [UpcomingCharges] as `GET /recurring/upcoming` sends them.
Map<String, dynamic> upcomingJson(UpcomingCharges upcoming) => {
  'through': wireDay(upcoming.through),
  'total_minor': upcoming.totalMinor,
  'charges': [
    for (final due in upcoming.due)
      {
        'series_id': due.seriesId,
        'label': due.label,
        'amount_minor': due.amountMinor,
        'due_on': wireDay(due.dueOn),
        'price_increase_minor': due.priceIncreaseMinor,
        ..._logo(due),
      },
  ],
  'missed': [
    for (final missed in upcoming.missed)
      {
        'series_id': missed.seriesId,
        'label': missed.label,
        'amount_minor': missed.amountMinor,
        'expected_on': wireDay(missed.expectedOn),
        ..._logo(missed),
      },
  ],
  'currency': upcoming.currency,
};

/// The dashboard's endpoints: the month, the habits, « À venir » (a failed
/// load when [upcoming] is null), the goals and the category catalog the rows
/// take their glyphs from. [months] answers a month the selector asks for;
/// any other month answers [state].
GoalsApi serveDashboard(
  FakeApi api, {
  required DashboardState state,
  DashboardHabits? habits,
  UpcomingCharges? upcoming,
  List<Goal> goals = const [],
  List<AppCategory> categories = const [],
  Map<String, DashboardState> months = const {},
}) {
  api.reply('GET', '/categories', [
    for (final category in categories) categoryJson(category),
  ]);
  api.on('GET', '/dashboard/month', (call) {
    final asked = call.query?['month'];
    return dashboardStateJson(months[asked] ?? state);
  });
  if (habits != null) api.reply('GET', '/dashboard/habits', habitsJson(habits));
  if (upcoming != null) {
    api.reply('GET', '/recurring/upcoming', upcomingJson(upcoming));
  } else {
    api.fail('GET', '/recurring/upcoming');
  }
  return GoalsApi(api, goals: goals);
}
