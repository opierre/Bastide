import 'dart:async';

import 'package:bastide/core/navigation/sidebar_controller.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_card.dart';
import 'package:bastide/core/widgets/app_segmented.dart';
import 'package:bastide/core/widgets/app_shell.dart';
import 'package:bastide/core/widgets/bar_charts.dart';
import 'package:bastide/core/widgets/motion/counting_text.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/core/widgets/state_views.dart';
import 'package:bastide/core/widgets/status_text.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/application/dashboard_habits_provider.dart';
import 'package:bastide/features/dashboard/application/upcoming_charges_provider.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/dashboard/presentation/category_habits.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_summary.dart';
import 'package:bastide/features/dashboard/domain/dashboard_trends.dart';
import 'package:bastide/features/dashboard/presentation/category_spending.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/dashboard/presentation/monthly_savings.dart';
import 'package:bastide/features/dashboard/presentation/reading_line.dart';
import 'package:bastide/features/transactions/application/review_count_provider.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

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

/// The text a reading-line figure shows: its own [Text] when it reads « — »,
/// the one its [CountingText] draws otherwise.
String _figureText(String key) =>
    (find
                .descendant(
                  of: _byKey(key),
                  matching: find.byType(Text),
                  matchRoot: true,
                )
                .evaluate()
                .single
                .widget
            as Text)
        .data!;

Text _figure(WidgetTester tester, String key) => tester.widget<Text>(
  find.descendant(
    of: _byKey(key),
    matching: find.byType(Text),
    matchRoot: true,
  ),
);

void main() {
  BuildContext ctx(WidgetTester tester) =>
      tester.element(find.byType(DashboardScreen));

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

    testWidgets('the rate reads against its goal on the repère', (
      tester,
    ) async {
      await _pump(tester, _state());

      expect(
        _figure(tester, 'dashboardSavingsRateValue').data,
        formatRatioPct(0.223, 'fr'),
      );
      final meter = tester.widget<RepereMeter>(
        _byKey('dashboardSavingsGoalBar'),
      );
      // Scale 0 to twice the goal: 22,3 % sits just past the middle mark.
      expect(meter.fraction, closeTo(0.5575, 0.0001));
      expect(meter.markFraction, 0.5);
      expect(
        meter.markLabel,
        'objectif ${formatRatioPct(0.2, 'fr', decimalDigits: 0)}',
      );
      expect(meter.tone, RepereTone.done);

      final status = tester.widget<StatusText>(
        _byKey('dashboardSavingsGoalReached'),
      );
      expect(status.label, 'Objectif atteint');
      expect(status.tone, StatusTone.positive);
      expect(
        tester.widget<Text>(_byKey('dashboardSavingsDelta')).data,
        ' · +1,9\u00A0pt depuis avril',
      );
    });

    testWidgets('a goal not met says so without an icon', (tester) async {
      await _pump(
        tester,
        _state(
          summary: specSummary(savingsRate: 0.18, savingsRateDeltaPct: -0.8),
        ),
      );

      expect(_byKey('dashboardSavingsGoalReached'), findsNothing);
      expect(
        tester.widget<Text>(_byKey('dashboardSavingsDelta')).data,
        'Objectif ${formatRatioPct(0.2, 'fr', decimalDigits: 0)} en cours'
        ' · −0,8\u00A0pt depuis avril',
      );
      expect(
        tester.widget<RepereMeter>(_byKey('dashboardSavingsGoalBar')).tone,
        RepereTone.normal,
      );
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

    testWidgets('signed figures; only Net takes the sign colour', (
      tester,
    ) async {
      await _pump(tester, _state());
      final colors = AppColors.of(ctx(tester));

      CountingText value(String id) =>
          tester.widget<CountingText>(_byKey('dashboardReadingValue-$id'));
      Color? color(String id) =>
          _figure(tester, 'dashboardReadingValue-$id').style?.color;
      expect(value('income').value, 285000);
      expect(value('expense').value, -221435);
      expect(value('net').value, 63565);
      expect(color('income'), isNot(colors.positive));
      expect(color('expense'), isNot(colors.negative));
      expect(color('net'), colors.positive);
      expect(
        find.descendant(
          of: _byKey('dashboardReading-income'),
          matching: find.text(_amount(285000)),
        ),
        findsOneWidget,
      );
      expect(find.text(_amount(-221435)), findsOneWidget);

      Icon icon(String id) => tester.widget<Icon>(
        find.descendant(
          of: _byKey('dashboardReadingTrend-$id'),
          matching: find.byType(Icon),
        ),
      );
      // A rise in expenses is bad news; a fall in net is bad news.
      expect(icon('income').icon, LucideIcons300.trendingUp);
      expect(icon('income').color, colors.positive);
      expect(icon('expense').icon, LucideIcons300.trendingUp);
      expect(icon('expense').color, colors.negative);
      expect(icon('net').icon, LucideIcons300.trendingDown);
      expect(icon('net').color, colors.negative);
      // The percent is unsigned: the icon carries the direction.
      expect(
        tester.widget<Text>(_byKey('dashboardReadingDelta-net')).data,
        formatRatioPct(0.061, 'fr'),
      );
      expect(find.text('vs avril'), findsNWidgets(3));
    });

    testWidgets('a flat month draws minus in textSecondary', (tester) async {
      await _pump(tester, _state(summary: specSummary(incomeDeltaPct: 0)));

      final icon = tester.widget<Icon>(
        find.descendant(
          of: _byKey('dashboardReadingTrend-income'),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.icon, LucideIcons300.minus);
      expect(icon.color, AppColors.of(ctx(tester)).textSecondary);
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

    for (final (themeName, theme, palette) in [
      ('dark', AppTheme.dark, CategoryColors.dark),
      ('light', AppTheme.light, CategoryColors.light),
    ]) {
      testWidgets('a custom category wears its own hue ($themeName)', (
        tester,
      ) async {
        await _pump(
          tester,
          _state(
            summary: specSummary(
              expenseMinor: 10000,
              byCategory: const [
                CategoryBreakdown(
                  categoryId: 'garden',
                  name: 'Jardin',
                  hue: 'cat6',
                  amountMinor: 7000,
                  pct: 70,
                ),
                CategoryBreakdown(
                  categoryId: 'misc',
                  name: 'Divers',
                  hue: 'cat0',
                  amountMinor: 3000,
                  pct: 30,
                ),
              ],
            ),
          ),
          theme: theme,
        );

        Color barColor(String id) {
          final bar = tester.widget<Container>(
            find.descendant(
              of: _byKey('dashboardSpendingRow-$id'),
              matching: find.byKey(const Key('dashboardSpendingBar')),
            ),
          );
          return (bar.decoration! as BoxDecoration).color!;
        }

        Color dotColor(String id) {
          final dot = tester.widget<Container>(
            find.descendant(
              of: _byKey('dashboardSpendingRow-$id'),
              matching: find.byKey(const Key('categoryLabelDot')),
            ),
          );
          return (dot.decoration! as BoxDecoration).color!;
        }

        expect(find.text('Jardin'), findsOneWidget);
        expect(barColor('garden'), palette.cat6);
        expect(dotColor('garden'), palette.cat6);
        expect(barColor('misc'), palette.cat0);
      });
    }

    testWidgets('a month without spending shows the note', (tester) async {
      await _pump(
        tester,
        _state(
          summary: specSummary(
            expenseMinor: 0,
            netMinor: 285000,
            savingsRate: 1,
            byCategory: const [],
          ),
        ),
      );

      expect(_byKey('dashboardCategoryEmpty'), findsOneWidget);
      expect(find.text('Aucune dépense ce mois.'), findsOneWidget);
    });
  });

  group('épargne mensuelle', () {
    testWidgets('bars only, the month in progress hatched', (tester) async {
      await _pump(tester, _state());

      final chart = tester.widget<SignedBarChart>(find.byType(SignedBarChart));
      expect(chart.values, hasLength(12));
      expect(chart.provisional, {11});
      // No view switch: the chart is bars only.
      expect(
        find.descendant(
          of: _byKey('dashboardMonthlySavings'),
          matching: find.byWidgetPredicate((w) => w is AppSegmented),
        ),
        findsNothing,
      );
      expect(
        tester.widget<AmountText>(_byKey('dashboardAverageSaved')).amountMinor,
        specTrends().averageSavedMinor,
      );
      expect(find.text('en moyenne sur 12\u00A0mois'), findsOneWidget);
    });

    testWidgets('an earlier month hatches nothing', (tester) async {
      // The window ends on May 2026, but the server's calendar has moved on
      // to July: no point is in progress.
      final trends = specTrends();
      await _pump(
        tester,
        _state(
          trends: DashboardTrends(
            savingsSeries: [
              for (final point in trends.savingsSeries)
                SavingsPoint(month: point.month, savedMinor: point.savedMinor),
            ],
            averageSavedMinor: trends.averageSavedMinor,
            currency: trends.currency,
          ),
        ),
      );

      expect(
        tester.widget<SignedBarChart>(find.byType(SignedBarChart)).provisional,
        isEmpty,
      );
    });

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

    testWidgets('a month without data keeps the panel with « — » figures', (
      tester,
    ) async {
      await _pump(
        tester,
        _state(
          summary: specSummary(
            incomeMinor: 0,
            expenseMinor: 0,
            netMinor: 0,
            savingsRate: 0,
            byCategory: const [],
          ),
        ),
      );

      expect(find.byType(EmptyStateView), findsNothing);
      for (final id in ['income', 'expense', 'net']) {
        final text = tester.widget<Text>(_byKey('dashboardReadingValue-$id'));
        expect(text.data, '—');
        expect(text.style?.color, AppColors.of(ctx(tester)).textTertiary);
        expect(_byKey('dashboardReadingTrend-$id'), findsNothing);
      }
      expect(find.text('Aucune dépense ce mois.'), findsOneWidget);
      // The savings chart keeps its own range.
      expect(find.byType(SignedBarChart), findsOneWidget);
    });

    testWidgets('loading draws the silhouette, not a spinner', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardControllerProvider.overrideWith(
              FakeLoadingDashboardController.new,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: DashboardScreen()),
          ),
        ),
      );
      await tester.pump();

      expect(_byKey('dashboardLoadingIndicator'), findsOneWidget);
      // The reading line, the two charts, then the band: the habits block
      // on the left half, « Objectifs » beside « À venir » on the right.
      expect(find.byType(SkeletonBlock), findsNWidgets(6));
      final habits = tester.getRect(_byKey('dashboardSkeletonHabits'));
      final goals = tester.getRect(_byKey('dashboardSkeletonGoals'));
      final upcoming = tester.getRect(_byKey('dashboardSkeletonUpcoming'));
      expect(goals.left, greaterThan(habits.right));
      expect(upcoming.left, greaterThan(goals.right));
      expect(goals.top, habits.top);
      expect(upcoming.top, habits.top);
      expect(goals.width, closeTo(upcoming.width, 1));
      expect(habits.width, closeTo(goals.width * 2 + AppSpacing.gutter, 1));
      expect(goals.height, lessThan(habits.height));
      expect(find.byType(CircularProgressIndicator), findsNothing);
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

    testWidgets('renders in the light theme', (tester) async {
      await _pump(tester, _state(), theme: AppTheme.light);

      expect(find.byType(ReadingLine), findsOneWidget);
      expect(
        _figure(tester, 'dashboardSavingsRateValue').style?.color,
        AppColors.light.text,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the collapsed sidebar draws the same blocks, wider', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardControllerProvider.overrideWith(
              () => FakeDashboardController(initialState: _state()),
            ),
            dashboardHabitsProvider.overrideWith((ref) async => specHabits()),
            sidebarCollapsedProvider.overrideWith(FakeCollapsedSidebar.new),
            reviewCountProvider.overrideWith((ref) async => 0),
          ],
          child: MaterialApp(
            locale: const Locale('fr'),
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AppShell(
              currentPath: DashboardScreen.path,
              onNavigate: (_) {},
              child: const DashboardScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ReadingLine), findsOneWidget);
      expect(find.byType(CategorySpending), findsOneWidget);
      expect(find.byType(MonthlySavings), findsOneWidget);
      expect(find.byType(CategoryHabits), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('par rapport à vos habitudes', () {
    testWidgets('sits under the charts, from the left edge', (tester) async {
      await _pump(tester, _state());

      final habits = tester.getRect(_byKey('dashboardHabits'));
      final spending = tester.getRect(_byKey('dashboardCategorySpending'));
      expect(habits.left, spending.left);
      expect(habits.top, greaterThan(spending.bottom));
      expect(tester.takeException(), isNull);
    });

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
  group('month change', () {
    final april = DateTime(2026, 4);
    // Invented figures for the month paged to: every measure moves.
    final aprilState = DashboardState(
      month: april,
      summary: specSummary(
        incomeMinor: 260000,
        expenseMinor: 196290,
        netMinor: 63710,
        savingsRate: 0.245,
        byCategory: [
          for (final category in specCategories)
            category.categoryId == 'c2'
                ? CategoryBreakdown(
                    categoryId: 'c2',
                    name: category.name,
                    hue: category.hue,
                    amountMinor: 30000,
                    pct: 15.3,
                  )
                : category,
        ],
      ),
      trends: DashboardTrends(
        savingsSeries: [
          for (final (i, point) in specTrends().savingsSeries.indexed)
            i == 9
                ? SavingsPoint(month: point.month, savedMinor: 20000)
                : point,
        ],
        averageSavedMinor: specTrends().averageSavedMinor,
        currency: 'EUR',
      ),
      hasTransactions: true,
    );
    final halfway = AppMotion.curve.transform(0.5);
    int between(int from, int to) => (from + (to - from) * halfway).round();

    Future<FakePagingDashboardController> pumpPaging(
      WidgetTester tester,
    ) async {
      _useDesktopSurface(tester);
      final controller = FakePagingDashboardController(
        initialState: _state(),
        months: {april: aprilState},
      );
      await tester.pumpWidget(
        _wrap(state: _state(), controller: () => controller),
      );
      return controller;
    }

    String rate() => _figureText('dashboardSavingsRateValue');
    String income() => _figureText('dashboardReadingValue-income');

    double foodBar(WidgetTester tester) => tester
        .widget<FractionallySizedBox>(
          find.ancestor(
            of: find.descendant(
              of: _byKey('dashboardSpendingRow-c2'),
              matching: _byKey('dashboardSpendingBar'),
            ),
            matching: find.byType(FractionallySizedBox),
          ),
        )
        .widthFactor!;

    /// March's bar against April's, the tallest: a ratio the axis cannot
    /// change.
    double marchToApril(WidgetTester tester) {
      final heights = <double>[];
      expect(
        find
            .descendant(
              of: find.byType(SignedBarChart),
              matching: find.byType(CustomPaint),
            )
            .first,
        paints..everything((method, arguments) {
          if (method == #drawRRect) {
            heights.add((arguments[0] as RRect).height);
          }
          return true;
        }),
      );
      // Eleven solid bars; May, in progress, is hatched.
      return heights[9] / heights[10];
    }

    testWidgets('the first build draws every value where it is', (
      tester,
    ) async {
      await pumpPaging(tester);
      await tester.pump();

      expect(rate(), formatRatioPct(0.223, 'fr'));
      expect(income(), _amount(285000));
      expect(foodBar(tester), closeTo(48620 / 95000, 1e-9));
      expect(marchToApril(tester), closeTo(54020 / 73710, 1e-6));
      await tester.pump(AppMotion.measure ~/ 2);
      expect(rate(), formatRatioPct(0.223, 'fr'));
      expect(income(), _amount(285000));
    });

    testWidgets('figures count and bars travel from the old month, on one '
        'clock', (tester) async {
      final controller = await pumpPaging(tester);
      await tester.pumpAndSettle();
      controller.hold = Completer<void>();

      unawaited(controller.changeMonth(april));
      await tester.pump();
      // The month on display stays while the next one loads.
      expect(_byKey('dashboardLoadingIndicator'), findsNothing);
      expect(rate(), formatRatioPct(0.223, 'fr'));

      controller.hold!.complete();
      // One frame for the state to land, one to build it; neither advances
      // the clock.
      await tester.pump();
      await tester.pump();
      await tester.pump(AppMotion.measure ~/ 2);
      // Halfway along the curve, all at once: the figures, the category
      // bar and the savings chart's bar.
      expect(rate(), formatRatioPct(between(2230, 2450) / 10000, 'fr'));
      expect(income(), _amount(between(285000, 260000)));
      expect(
        foodBar(tester),
        closeTo(48620 / 95000 + (30000 - 48620) / 95000 * halfway, 1e-6),
      );
      expect(
        marchToApril(tester),
        closeTo((54020 + (20000 - 54020) * halfway) / 73710, 1e-3),
      );
      // Row amounts change at once.
      expect(
        find.descendant(
          of: _byKey('dashboardSpendingRow-c2'),
          matching: find.text(
            formatAmount(amountMinor: 30000, currency: 'EUR', locale: 'fr'),
          ),
        ),
        findsOneWidget,
      );

      await tester.pump(AppMotion.measure ~/ 2);
      expect(rate(), formatRatioPct(0.245, 'fr'));
      expect(income(), _amount(260000));
      expect(foodBar(tester), closeTo(30000 / 95000, 1e-9));
      expect(marchToApril(tester), closeTo(20000 / 73710, 1e-6));
    });

    testWidgets('reduced motion lands everything at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final controller = await pumpPaging(tester);
      await tester.pumpAndSettle();

      await controller.changeMonth(april);
      await tester.pump();
      await tester.pump();
      expect(rate(), formatRatioPct(0.245, 'fr'));
      expect(income(), _amount(260000));
      expect(foodBar(tester), closeTo(30000 / 95000, 1e-9));
      expect(marchToApril(tester), closeTo(20000 / 73710, 1e-6));
    });
  });
}
