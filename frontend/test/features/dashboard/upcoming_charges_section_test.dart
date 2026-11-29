import 'package:bastide/core/l10n/date_display.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/application/upcoming_charges_provider.dart';
import 'package:bastide/features/dashboard/domain/upcoming_charges.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/dashboard/presentation/upcoming_charges_section.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/fake_dashboard_controller.dart';
import '../../support/goals_fixtures.dart';

const _nbsp = noBreakSpace;

/// Two charges still due, the first one up by 2,00 €, and one missed.
UpcomingCharges _upcoming({
  List<UpcomingDue>? due,
  List<UpcomingMissed>? missed,
}) {
  final dueRows =
      due ??
      [
        UpcomingDue(
          seriesId: 's1',
          label: 'Streamco',
          amountMinor: -1549,
          logo: null,
          dueOn: DateTime(2026, 5, 15),
          priceIncreaseMinor: -200,
        ),
        UpcomingDue(
          seriesId: 's2',
          label: 'Musiq Famille',
          amountMinor: -1799,
          logo: null,
          dueOn: DateTime(2026, 5, 22),
        ),
      ];
  return UpcomingCharges(
    through: DateTime(2026, 5, 31),
    totalMinor: dueRows.fold(0, (sum, row) => sum + row.amountMinor),
    due: dueRows,
    missed:
        missed ??
        [
          UpcomingMissed(
            seriesId: 's3',
            label: 'Forme Club',
            amountMinor: -2999,
            logo: null,
            expectedOn: DateTime(2026, 5, 5),
          ),
        ],
    currency: 'EUR',
  );
}

class _Probe extends StatelessWidget {
  const _Probe(this.location);

  final String location;

  @override
  Widget build(BuildContext context) =>
      Text(location, key: const Key('routeProbe'));
}

Widget _wrap({
  required UpcomingCharges? upcoming,
  List<Goal> goals = const [],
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
      goalsControllerProvider.overrideWith(
        () => FakeGoalsController(initialGoals: goals),
      ),
      upcomingChargesProvider.overrideWith(
        (ref) async => upcoming ?? (throw StateError('offline')),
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
  required UpcomingCharges? upcoming,
  List<Goal> goals = const [],
  Locale locale = const Locale('fr'),
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _wrap(upcoming: upcoming, goals: goals, locale: locale),
  );
  await tester.pumpAndSettle();
}

Finder _byKey(String key) => find.byKey(Key(key));

String _money(int minor, {String locale = 'fr'}) =>
    formatAmount(amountMinor: minor, currency: 'EUR', locale: locale);

void main() {
  testWidgets('heading reads the month end and the total without the missed '
      'charge', (tester) async {
    await _pump(tester, upcoming: _upcoming());

    expect(find.text('À venir d’ici le 31${_nbsp}mai'), findsOneWidget);
    // −15,49 € − 17,99 €: the missed −29,99 € stays out.
    expect(
      tester.widget<Text>(_byKey('dashboardUpcomingTotal')).data,
      _money(-3348),
    );
    expect(find.text('Tous les abonnements'), findsOneWidget);
  });

  testWidgets('a row opens its series in Abonnements', (tester) async {
    await _pump(tester, upcoming: _upcoming());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );

    await tester.tap(_byKey('dashboardUpcomingRow-s2'));
    await tester.pumpAndSettle();

    expect(container.read(selectedSeriesProvider), 's2');
    expect(find.text('/subscriptions'), findsOneWidget);
  });

  testWidgets('hidden when nothing is left to charge, or on a failed load', (
    tester,
  ) async {
    await _pump(
      tester,
      upcoming: _upcoming(due: const [], missed: const []),
    );
    expect(find.byType(UpcomingChargesSection), findsNothing);

    await _pump(tester, upcoming: null);
    expect(find.byType(UpcomingChargesSection), findsNothing);
  });
}
