import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/domain/upcoming_charges.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import '../../support/dashboard_api.dart';
import '../../support/fake_api.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/goals_fixtures.dart';

String _money(int amountMinor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(amountMinor, currency: 'EUR');

FakeApi _api({
  required DashboardState state,
  DashboardHabits? habits,
  UpcomingCharges? upcoming,
  List<Goal> goals = const [],
}) {
  final api = FakeApi();
  serveDashboard(
    api,
    state: state,
    habits: habits,
    upcoming: upcoming,
    goals: goals,
  );
  return api;
}

Widget _wrap({
  required List<Goal> goals,
  UpcomingCharges? upcoming,
  Locale locale = const Locale('fr'),
}) {
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(
        _api(
          state: DashboardState(
            month: DateTime(2026, 5),
            summary: specSummary(),
            trends: specTrends(),
            hasTransactions: true,
          ),
          habits: specHabits(),
          upcoming: upcoming,
          goals: goals,
        ),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: DashboardScreen()),
    ),
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String _richText(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).textSpan!.toPlainText();

Finder _byKey(String key) => find.byKey(Key(key));

void main() {
  testWidgets('the dashboard lists its goals without asking for the archived '
      'ones', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        goals: [
          testGoal(id: 'g1'),
          testGoal(id: 'g2', name: 'Voyage Japon', status: GoalStatus.archived),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(_byKey('dashboardGoalRow-g1'), findsOneWidget);
    expect(_byKey('dashboardGoalRow-g2'), findsNothing);
    final api =
        ProviderScope.containerOf(
              tester.element(find.byType(DashboardScreen)),
            ).read(apiClientProvider)
            as FakeApi;
    final goalReads = api.callsTo('GET', '/goals');
    expect(goalReads, hasLength(1));
    expect(goalReads.single.query?['status'], isNull);
  });

  testWidgets('an archived goal leaves the dashboard', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        goals: [
          testGoal(id: 'g1'),
          testGoal(id: 'g2', name: 'Voyage Japon'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(_byKey('dashboardGoalRow-g1'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );
    // The goals panel archives from its own loaded state.
    await container.read(goalsControllerProvider.future);
    await container.read(goalsControllerProvider.notifier).archive('g1');
    await tester.pumpAndSettle();

    expect(_byKey('dashboardGoalRow-g1'), findsNothing);
    expect(_byKey('dashboardGoalRow-g2'), findsOneWidget);
  });

  testWidgets('the section formats its amounts for en', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(goals: [testGoal()], locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Goals'), findsWidgets);
    expect(find.text('All goals'), findsOneWidget);
    expect(
      _richText(tester, const Key('dashboardGoalAmounts-g1')),
      '${_money(640000, locale: 'en')} / ${_money(1000000, locale: 'en')}',
    );
  });
}
