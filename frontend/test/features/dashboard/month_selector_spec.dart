import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_summary.dart';
import 'package:bastide/features/dashboard/presentation/month_selector.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/dashboard_api.dart';
import '../../support/fake_api.dart';

const _summary = DashboardSummary(
  incomeMinor: 285000,
  expenseMinor: 221435,
  netMinor: 63565,
  savingsRate: 0.223,
  incomeDeltaPct: 0,
  expenseDeltaPct: 0,
  netDeltaPct: 0,
  savingsRateDeltaPct: 0,
  byCategory: [],
  currency: 'EUR',
);

Widget _wrap(FakeApi api) {
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      locale: const Locale('fr'),
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: Center(child: DashboardTopBarActions())),
    ),
  );
}

/// The dashboard opens on [month]; any other month answers the same figures.
FakeApi _apiAt(DateTime month) {
  final api = FakeApi();
  serveDashboard(
    api,
    state: DashboardState(
      month: month,
      summary: _summary,
      trends: specTrends(),
      hasTransactions: true,
    ),
  );
  return api;
}

void main() {
  testWidgets('paging the year and picking a month selects that month', (
    tester,
  ) async {
    final api = _apiAt(DateTime(2026, 5));
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dashboardMonthPickerButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboardYearPrev')));
    await tester.pumpAndSettle();

    expect(find.text('2025'), findsOneWidget);

    await tester.tap(find.byKey(const Key('dashboardPickerMonth-3')));
    await tester.pumpAndSettle();

    expect(api.callsTo('GET', '/dashboard/month').last.query, {
      'month': '2025-03',
    });
    // The choice closes the popover — the picker is not a panel that lingers.
    expect(find.byKey(const Key('dashboardPickerYearLabel')), findsNothing);
  });
}
