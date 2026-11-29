import 'package:bastide/core/theme/app_theme.dart';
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
import 'package:go_router/go_router.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/goals_fixtures.dart';

/// Two charges still due this month.
UpcomingCharges _upcoming() => UpcomingCharges(
  through: DateTime(2026, 5, 31),
  totalMinor: -3348,
  due: [
    UpcomingDue(
      seriesId: 's1',
      label: 'Streamco',
      amountMinor: -1549,
      logo: null,
      dueOn: DateTime(2026, 5, 15),
    ),
    UpcomingDue(
      seriesId: 's2',
      label: 'Musiq Famille',
      amountMinor: -1799,
      logo: null,
      dueOn: DateTime(2026, 5, 22),
    ),
  ],
  missed: const [],
  currency: 'EUR',
);

class _Probe extends StatelessWidget {
  const _Probe(this.location);

  final String location;

  @override
  Widget build(BuildContext context) =>
      Text(location, key: const Key('routeProbe'));
}

/// [upcoming] `null` stands for a failed load.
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
  required UpcomingCharges? upcoming,
  Locale locale = const Locale('fr'),
}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: DashboardScreen()),
      ),
      for (final path in ['/subscriptions', '/goals', '/transactions'])
        GoRoute(path: path, builder: (context, state) => _Probe(path)),
    ],
  );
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
    child: MaterialApp.router(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required List<Goal> goals,
  required UpcomingCharges? upcoming,
  Locale locale = const Locale('fr'),
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _wrap(goals: goals, upcoming: upcoming, locale: locale),
  );
  await tester.pumpAndSettle();
}

Finder _byKey(String key) => find.byKey(Key(key));

void main() {
  testWidgets('a goal row opens Objectifs with that goal selected', (
    tester,
  ) async {
    await _pump(tester, goals: specGoals(), upcoming: _upcoming());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );

    await tester.tap(_byKey('dashboardGoalRow-g2'));
    await tester.pumpAndSettle();

    expect(container.read(selectedGoalProvider), 'g2');
    expect(find.text('/goals'), findsOneWidget);
  });

  testWidgets('« Tous les objectifs » opens Objectifs', (tester) async {
    await _pump(tester, goals: specGoals(), upcoming: null);

    await tester.tap(_byKey('dashboardGoalsViewAll'));
    await tester.pumpAndSettle();

    expect(find.text('/goals'), findsOneWidget);
  });
}
