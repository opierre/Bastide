import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/application/dashboard_habits_provider.dart';
import 'package:bastide/features/dashboard/application/upcoming_charges_provider.dart';
import 'package:bastide/features/dashboard/domain/upcoming_charges.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/fake_dashboard_controller.dart';
import '../../support/goals_fixtures.dart';

String _money(int amountMinor, {String locale = 'fr'}) =>
    formatAmount(amountMinor: amountMinor, currency: 'EUR', locale: locale);

Widget _wrap({
  required List<Goal> goals,
  UpcomingCharges? upcoming,
  Locale locale = const Locale('fr'),
}) {
  return ProviderScope(
    overrides: [
      dashboardControllerProvider.overrideWith(
        () => FakeDashboardController(
          initialState: DashboardState(
            month: DateTime(2026, 5),
            summary: specSummary(),
            trends: specTrends(),
            hasTransactions: true,
          ),
        ),
      ),
      dashboardHabitsProvider.overrideWith((ref) async => specHabits()),
      goalsControllerProvider.overrideWith(
        () => FakeGoalsController(initialGoals: goals),
      ),
      upcomingChargesProvider.overrideWith(
        (ref) async => upcoming ?? (throw StateError('offline')),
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
