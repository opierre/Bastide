import 'package:bastide/core/l10n/date_display.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/application/upcoming_charges_provider.dart';
import 'package:bastide/features/dashboard/domain/upcoming_charges.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/presentation/subscriptions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import '../../support/dashboard_api.dart';
import '../../support/fake_api.dart';
import 'package:go_router/go_router.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';
import '../../support/pump_panel.dart';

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
  return routedPanelApp(
    router,
    api: _api(
      state: DashboardState(
        month: DateTime(2026, 5),
        summary: specSummary(),
        trends: specTrends(),
        hasTransactions: true,
      ),
      upcoming: upcoming,
      goals: goals,
    ),
    locale: locale,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required UpcomingCharges? upcoming,
  List<Goal> goals = const [],
  Locale locale = const Locale('fr'),
  Size size = const Size(1440, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _wrap(upcoming: upcoming, goals: goals, locale: locale),
  );
  await tester.pumpAndSettle();
}

Finder _byKey(String key) => find.byKey(Key(key));

String _money(int minor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(minor, currency: 'EUR');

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

  testWidgets('a series archived from its detail leaves « À venir », and '
      'comes back once unarchived', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final api = _api(
      state: DashboardState(
        month: DateTime(2026, 5),
        summary: specSummary(),
        trends: specTrends(),
        hasTransactions: true,
      ),
      upcoming: _upcoming(),
    );
    final recurring = RecurringApi(
      api,
      series: [
        testSeries(id: 's1', label: 'Streamco'),
        testSeries(id: 's2', label: 'Musiq Famille'),
      ],
    );
    // « À venir » leaves archived series out. After the recurring routes,
    // whose `/recurring/:id` would otherwise answer it.
    api.on('GET', '/recurring/upcoming', (_) {
      final archived = {
        for (final s in recurring.series)
          if (s['archived'] == true) s['id'],
      };
      final upcoming = _upcoming();
      return upcomingJson(
        _upcoming(
          due: [
            for (final due in upcoming.due)
              if (!archived.contains(due.seriesId)) due,
          ],
        ),
      );
    });
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: DashboardScreen()),
        ),
        GoRoute(
          path: '/subscriptions',
          builder: (context, state) => Scaffold(
            appBar: AppBar(actions: const [SubscriptionsTopBarActions()]),
            body: const SubscriptionsScreen(),
          ),
        ),
      ],
    );
    await tester.pumpWidget(routedPanelApp(router, api: api));
    await tester.pumpAndSettle();
    // Held across the navigation, so the refresh has to come from the archive
    // itself rather than from « À venir » being read afresh on the way back.
    final held = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    ).listen(upcomingChargesProvider, (_, _) {});
    addTearDown(held.close);

    Future<void> choose(String label) async {
      await tester.tap(_byKey('seriesDetailMore'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: _byKey('seriesDetailArchive'),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    await tester.tap(_byKey('dashboardUpcomingRow-s2'));
    await tester.pumpAndSettle();
    await choose('Archiver');
    router.go('/');
    await tester.pumpAndSettle();

    expect(_byKey('dashboardUpcomingRow-s1'), findsOneWidget);
    expect(_byKey('dashboardUpcomingRow-s2'), findsNothing);

    router.go('/subscriptions');
    await tester.pumpAndSettle();
    await choose('Désarchiver');
    router.go('/');
    await tester.pumpAndSettle();

    expect(_byKey('dashboardUpcomingRow-s2'), findsOneWidget);
    expect(recurring.archivedIds, ['s2']);
    expect(recurring.unarchivedIds, ['s2']);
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

  testWidgets('a long name takes the room the row has and is cut off only '
      'when it would overflow', (tester) async {
    UpcomingCharges named(String label) => _upcoming(
      due: [
        UpcomingDue(
          seriesId: 's1',
          label: label,
          amountMinor: -1549,
          logo: null,
          dueOn: DateTime(2026, 5, 15),
        ),
      ],
      missed: const [],
    );
    RenderParagraph label() => tester.renderObject<RenderParagraph>(
      find.descendant(
        of: _byKey('dashboardUpcomingLabel-s1'),
        matching: find.byType(RichText),
      ),
    );
    double rightOf(String key) => tester.getTopRight(_byKey(key)).dx;

    for (final locale in const [Locale('fr'), Locale('en')]) {
      for (final size in const [Size(1320, 640), Size(1440, 900)]) {
        // Wider than the 150 px the label used to be held to.
        await _pump(
          tester,
          upcoming: named('Assurance habitation'),
          locale: locale,
          size: size,
        );
        expect(label().didExceedMaxLines, isFalse, reason: '$locale $size');
        expect(
          tester.getSize(_byKey('dashboardUpcomingLabel-s1')).width,
          greaterThan(150),
        );
        final amountRight = rightOf('dashboardUpcomingAmount-s1');

        await _pump(
          tester,
          upcoming: named('Assurance habitation ' * 10),
          locale: locale,
          size: size,
        );
        expect(label().didExceedMaxLines, isTrue, reason: '$locale $size');
        expect(tester.takeException(), isNull);
        // The amount keeps its right edge whatever the name's length.
        expect(rightOf('dashboardUpcomingAmount-s1'), amountRight);
      }
    }
  });
}
