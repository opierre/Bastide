import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_card.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/core/widgets/state_views.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/application/dashboard_habits_provider.dart';
import 'package:bastide/features/dashboard/application/upcoming_charges_provider.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_summary.dart';
import 'package:bastide/features/dashboard/domain/dashboard_trends.dart';
import 'package:bastide/features/dashboard/presentation/category_spending.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/dashboard/presentation/reading_line.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/route_probe.dart';
import '../../support/dashboard_fixtures.dart';
import '../../support/fake_dashboard_controller.dart';
import '../../support/goals_fixtures.dart';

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

Widget _wrap({
  required DashboardState state,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  bool routed = false,
  DashboardController Function()? controller,
}) {
  return ProviderScope(
    overrides: [
      dashboardControllerProvider.overrideWith(
        controller ?? () => FakeDashboardController(initialState: state),
      ),
      dashboardHabitsProvider.overrideWith((ref) async => specHabits()),
      // No side block: the band's layouts are covered in
      // `dashboard_band_test.dart`.
      goalsControllerProvider.overrideWith(
        () => FakeGoalsController(initialGoals: const []),
      ),
      upcomingChargesProvider.overrideWith(
        (ref) async => throw StateError('offline'),
      ),
    ],
    child: routed
        ? MaterialApp.router(
            locale: locale,
            theme: theme ?? AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: probeRouter(const DashboardScreen()),
          )
        : MaterialApp(
            locale: locale,
            theme: theme ?? AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: const DashboardScreen()),
          ),
  );
}

/// The panel is drawn for the 1440×900 desktop frame the design targets.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String _amount(int minor, {String locale = 'fr'}) => formatAmount(
  amountMinor: minor,
  currency: 'EUR',
  locale: locale,
  showPositiveSign: true,
);

Future<void> _pump(
  WidgetTester tester,
  DashboardState state, {
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) async {
  _useDesktopSurface(tester);
  await tester.pumpWidget(_wrap(state: state, locale: locale, theme: theme));
  await tester.pumpAndSettle();
}

Finder _byKey(String key) => find.byKey(Key(key));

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
      // No card around it, no card anywhere on the panel.
      expect(find.byType(AppCard), findsNothing);
    });

    testWidgets('the mark and the status follow the user\'s goal', (
      tester,
    ) async {
      await _pump(
        tester,
        _state(summary: specSummary(savingsRate: 0.223, savingsRateGoal: 0.30)),
      );

      final meter = tester.widget<RepereMeter>(
        _byKey('dashboardSavingsGoalBar'),
      );
      expect(
        meter.markLabel,
        'objectif ${formatRatioPct(0.3, 'fr', decimalDigits: 0)}',
      );
      expect(meter.fraction, closeTo(0.223 / 0.6, 0.0001));
      expect(meter.tone, RepereTone.normal);
      expect(_byKey('dashboardSavingsGoalReached'), findsNothing);
      expect(
        tester.widget<Text>(_byKey('dashboardSavingsDelta')).data,
        'Objectif ${formatRatioPct(0.3, 'fr', decimalDigits: 0)} en cours'
        ' · +1,9\u00A0pt depuis avril',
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
  });

  group('épargne mensuelle', () {
    testWidgets('hovering a month names its signed amount', (tester) async {
      await _pump(tester, _state());

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(_byKey('signedBarSlot-8')));
      await tester.pumpAndSettle();

      final card = find.byKey(const Key('signedBarTooltip'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining(_amount(-11840), findRichText: true),
        ),
        findsOneWidget,
      );
    });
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
    testWidgets('a row opens Transactions on its category and month', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(state: _state(), routed: true));
      await tester.pumpAndSettle();

      await tester.tap(_byKey('dashboardHabitRow-c4'));
      await tester.pumpAndSettle();

      expect(
        probedLocation(tester.widget(_byKey('routeProbe'))),
        '/transactions',
      );
      final filters = ProviderScope.containerOf(
        tester.element(_byKey('routeProbe')),
      ).read(transactionFiltersProvider);
      expect(filters.categoryId, 'c4');
      expect(filters.dateFrom, DateTime(2026, 5));
      expect(filters.dateTo, DateTime(2026, 5, 31));
    });
  });
}
