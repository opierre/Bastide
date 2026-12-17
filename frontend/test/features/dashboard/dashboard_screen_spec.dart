import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/category_icons.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/core/widgets/state_views.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_summary.dart';
import 'package:bastide/features/dashboard/domain/dashboard_trends.dart';
import 'package:bastide/features/dashboard/presentation/category_spending.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/dashboard/presentation/reading_line.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import 'package:bastide/features/dashboard/domain/upcoming_charges.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import '../../support/dashboard_api.dart';
import '../../support/fake_api.dart';

import '../../support/route_probe.dart';
import '../../support/dashboard_fixtures.dart';
import '../../support/pump_panel.dart';
import 'package:bastide/core/widgets/app_icon.dart';

DashboardState _state({
  DashboardSummary? summary,
  DashboardTrends? trends,
  bool hasTransactions = true,
}) => DashboardState(
  month: DateTime(2026, 5),
  summary: summary ?? specSummary(),
  trends: trends ?? specTrends(),
  hasTransactions: hasTransactions,
);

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
  required DashboardState state,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  bool routed = false,
}) {
  // No side block: the band's layouts are covered in
  // `dashboard_band_test.dart`.
  final api = _api(state: state, habits: specHabits(), goals: const []);
  return routed
      ? routedPanelApp(
          probeRouter(const DashboardScreen()),
          api: api,
          locale: locale,
          theme: theme,
        )
      : panelApp(
          const Scaffold(body: DashboardScreen()),
          api: api,
          locale: locale,
          theme: theme,
        );
}

/// The panel is drawn for the 1440×900 desktop frame the design targets.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String _amount(int minor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(minor, currency: 'EUR', signed: true);

Future<void> _pump(
  WidgetTester tester,
  DashboardState state, {
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) async {
  _useDesktopSurface(tester);
  await tester.pumpWidget(_wrap(state: state, locale: locale, theme: theme));
  await tester.pumpAndSettle();
}

Finder _byKey(String key) => find.byKey(Key(key));

List<double> _barWidths(WidgetTester tester) {
  final bars = _byKey('dashboardSpendingBar');
  return [
    for (var i = 0; i < bars.evaluate().length; i++)
      tester.getSize(bars.at(i)).width,
  ];
}

Text _figure(WidgetTester tester, String key) => tester.widget<Text>(
  find.descendant(
    of: _byKey(key),
    matching: find.byType(Text),
    matchRoot: true,
  ),
);

void main() {
  group('reading line', () {
    testWidgets('leads with the savings rate, then income, expenses, net', (
      tester,
    ) async {
      await _pump(tester, _state());

      final xs = [
        for (final id in ['savings', 'income', 'expense', 'net'])
          tester.getTopLeft(_byKey('dashboardReading-$id')).dx,
      ];
      for (var i = 1; i < xs.length; i++) {
        expect(xs[i], greaterThan(xs[i - 1]));
      }
      expect(
        tester.getSize(_byKey('dashboardReading-savings')).width,
        ReadingLine.leadWidth,
      );
    });

    testWidgets('no income: the rate is « — » and the repère is not drawn', (
      tester,
    ) async {
      await _pump(
        tester,
        _state(
          summary: specSummary(
            incomeMinor: 0,
            netMinor: -221435,
            savingsRate: 0,
          ),
        ),
      );

      expect(_figure(tester, 'dashboardSavingsRateValue').data, '—');
      expect(_byKey('dashboardSavingsGoalBar'), findsNothing);
    });

    testWidgets('no previous month to compare: no trend, no « depuis » delta', (
      tester,
    ) async {
      await _pump(
        tester,
        _state(
          summary: specSummary(
            incomeDeltaPct: null,
            expenseDeltaPct: null,
            netDeltaPct: null,
            savingsRateDeltaPct: null,
          ),
        ),
      );

      for (final id in ['income', 'expense', 'net']) {
        expect(_byKey('dashboardReadingTrend-$id'), findsNothing);
      }
      expect(_byKey('dashboardSavingsGoalReached'), findsOneWidget);
      expect(find.textContaining('depuis'), findsNothing);
    });
  });

  group('dépenses par catégorie', () {
    testWidgets('ranks the categories, largest first, with the total', (
      tester,
    ) async {
      await _pump(tester, _state());

      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(
              'dashboardSpendingRow-',
            ),
      );
      expect(rows, findsNWidgets(7));
      final ys = [
        for (final id in ['c1', 'c2', 'c3', 'c4', 'c5', 'c6', 'c7'])
          tester.getTopLeft(_byKey('dashboardSpendingRow-$id')).dy,
      ];
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i], greaterThan(ys[i - 1]));
      }
      expect(
        tester.getSize(_byKey('dashboardSpendingRow-c1')).height,
        CategorySpending.rowHeight,
      );
      expect(
        tester.widget<AmountText>(_byKey('dashboardCategoryTotal')).amountMinor,
        221435,
      );

      // Bars are measured against the largest row.
      final bars = find.byKey(const Key('dashboardSpendingBar'));
      final first = tester.getSize(bars.at(0)).width;
      final second = tester.getSize(bars.at(1)).width;
      expect(second / first, closeTo(48620 / 95000, 0.01));
      expect(tester.getSize(bars.at(0)).height, 6);
    });

    testWidgets('each row leads with its category glyph, the bars aligned', (
      tester,
    ) async {
      await _pump(tester, _state());

      final housing = find.descendant(
        of: _byKey('dashboardSpendingRow-c1'),
        matching: find.byType(AppIcon),
      );
      expect(
        tester.widget<AppIcon>(housing).icon,
        CategoryIcons.forKey('house'),
      );
      expect(
        find.descendant(
          of: _byKey('dashboardCategorySpending'),
          matching: _byKey('categoryLabelDot'),
        ),
        findsNothing,
      );
      final bars = find.byKey(const Key('dashboardSpendingBar'));
      expect(
        tester.getTopLeft(bars.at(0)).dx,
        tester.getTopLeft(bars.at(6)).dx,
      );
    });
  });

  group('opening the panel', () {
    /// The first frame the spending bars are drawn on, and their widths.
    Future<List<double>> firstBarWidths(WidgetTester tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(state: _state()));
      final bars = find.byKey(const Key('dashboardSpendingBar'));
      for (var i = 0; i < 20 && bars.evaluate().isEmpty; i++) {
        await tester.pump();
      }
      return _barWidths(tester);
    }

    testWidgets('the bars grow from 0 to their length', (tester) async {
      final first = await firstBarWidths(tester);
      await tester.pumpAndSettle();
      expect(first.first, lessThan(_barWidths(tester).first));
    });

    testWidgets('with reduce motion, the bars are drawn at full length', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      final first = await firstBarWidths(tester);
      await tester.pumpAndSettle();
      expect(first, isNotEmpty);
      expect(first, _barWidths(tester));
    });

    for (final row in ['dashboardSpendingRow-c1', 'dashboardHabitRow-c4']) {
      testWidgets('hovering $row does not replay the growth', (tester) async {
        await _pump(tester, _state());
        final settled = _barWidths(tester);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        for (final spot in [tester.getCenter(_byKey(row)), Offset.zero]) {
          await mouse.moveTo(spot);
          await tester.pump();
          expect(_barWidths(tester), settled);
          expect(tester.hasRunningAnimations, isFalse);
        }
      });
    }
  });

  group('states', () {
    testWidgets('no transaction at all: the empty state', (tester) async {
      await _pump(tester, _state(hasTransactions: false));

      expect(find.byType(EmptyStateView), findsOneWidget);
      expect(find.text('Aucune donnée pour ce mois'), findsOneWidget);
      expect(_byKey('dashboardGoToImportsButton'), findsOneWidget);
      expect(find.byType(PrimaryButton), findsOneWidget);
      expect(find.byType(ReadingLine), findsNothing);
    });

    testWidgets('a newer user reads the savings average over their months', (
      tester,
    ) async {
      await _pump(tester, _state(trends: specTrends(monthsCounted: 2)));

      expect(find.text('en moyenne sur 2\u00A0mois'), findsOneWidget);
    });

    testWidgets('renders in en', (tester) async {
      await _pump(tester, _state(), locale: const Locale('en'));

      expect(find.text('Savings rate'), findsOneWidget);
      expect(
        find.descendant(
          of: _byKey('dashboardReading-income'),
          matching: find.text(_amount(285000, locale: 'en')),
        ),
        findsOneWidget,
      );
      expect(_amount(285000, locale: 'en'), '+€2,850.00');
      expect(find.text('vs April'), findsNWidgets(3));
      expect(find.text('Spending by category'), findsOneWidget);
      expect(find.text('Monthly savings'), findsOneWidget);
      expect(find.text('on average over 12\u00A0months'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('par rapport à vos habitudes', () {
    testWidgets('a row opens « Toutes » on its category and month', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(state: _state(), routed: true));
      await tester.pumpAndSettle();
      // Last seen on « À vérifier », which shows none of the list's filters.
      ProviderScope.containerOf(
        tester.element(find.byType(DashboardScreen)),
      ).read(transactionFiltersProvider.notifier).setNeedsReview(true);

      await tester.tap(_byKey('dashboardHabitRow-c4'));
      await tester.pumpAndSettle();

      expect(
        probedLocation(tester.widget(_byKey('routeProbe'))),
        '/transactions',
      );
      final filters = ProviderScope.containerOf(
        tester.element(_byKey('routeProbe')),
      ).read(transactionFiltersProvider);
      expect(filters.isReviewTab, isFalse);
      expect(filters.categoryId, 'c4');
      expect(filters.dateFrom, DateTime(2026, 5));
      expect(filters.dateTo, DateTime(2026, 5, 31));
    });
  });
}
