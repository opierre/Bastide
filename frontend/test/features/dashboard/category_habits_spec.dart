import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/category_icons.dart';
import 'package:bastide/core/widgets/state_views.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import 'package:bastide/features/dashboard/presentation/category_habits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/categories_fixtures.dart';
import '../../support/dashboard_api.dart';
import '../../support/dashboard_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/pump_panel.dart';
import 'package:bastide/core/widgets/app_icon.dart';

String _money(int minor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(minor, currency: 'EUR');

Finder _byKey(String key) => find.byKey(Key(key));

Iterable<String> _rowIds(WidgetTester tester) => tester
    .widgetList(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('dashboardHabitRow-'),
      ),
    )
    .map(
      (w) => (w.key! as ValueKey<String>).value.substring(
        'dashboardHabitRow-'.length,
      ),
    );

/// The dashboard on [habits]' month, serving them; [fails] answers the
/// habits read with an error instead.
FakeApi _api(DashboardHabits habits, {bool fails = false}) {
  final api = FakeApi();
  serveDashboard(
    api,
    state: DashboardState(
      month: habits.month,
      summary: specSummary(),
      trends: specTrends(),
      hasTransactions: true,
    ),
    habits: habits,
    // « Cadeaux » is the user's own, on the glyph they picked.
    categories: [
      testCategory(),
      testCategory(
        id: 'gifts',
        name: 'Cadeaux',
        icon: 'gift',
        color: 'cat7',
        isSystem: false,
      ),
    ],
  );
  if (fails) api.fail('GET', '/dashboard/habits');
  return api;
}

Future<void> _pump(
  WidgetTester tester,
  DashboardHabits habits, {
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  double height = 420,
  ValueChanged<String?>? onTap,
  bool fails = false,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    panelApp(
      Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            // Half the content width of the 1440 px frame.
            width: 556,
            height: height,
            child: DashboardHabitsBlock(
              onCategoryTap: (categoryId, _) => onTap?.call(categoryId),
            ),
          ),
        ),
      ),
      api: _api(habits, fails: fails),
      locale: locale,
      theme: theme,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('CategoryHabits', () {
    testWidgets('heading total, header, and rows in the API order', (
      tester,
    ) async {
      await _pump(tester, specHabits());

      expect(find.text('Par rapport à vos habitudes'), findsOneWidget);
      expect(
        tester.widget<Text>(_byKey('dashboardHabitsTotal')).data,
        '${_money(10299)} de plus que votre moyenne',
      );
      expect(find.text('Catégorie'), findsOneWidget);
      expect(
        tester.widget<Text>(_byKey('dashboardHabitsAverageHeader')).data,
        'moyenne sur 12 mois',
      );
      expect(
        tester.widget<Text>(_byKey('dashboardHabitsMonthHeader')).data,
        'Mai',
      );
      expect(find.text('Écart'), findsOneWidget);
      expect(_rowIds(tester), ['c2', 'c5', 'c4', 'c7', 'c6', 'c3', 'gifts']);
      expect(
        tester.getSize(_byKey('dashboardHabitRow-c2')).height,
        AppSizes.tableRow,
      );
      // The month's amount is unsigned and neutral.
      final amount = tester.widget<AmountText>(
        _byKey('dashboardHabitAmount-c2'),
      );
      expect(amount.amountMinor, 48620);
      expect(amount.colorize, isFalse);
      expect(find.text(_money(48620)), findsOneWidget);
    });

    testWidgets(
      'each category leads with its glyph, a custom one with its own',
      (tester) async {
        await _pump(tester, specHabits());

        IconData glyph(String id) => tester
            .widget<AppIcon>(
              find
                  .descendant(
                    of: _byKey('dashboardHabitRow-$id'),
                    matching: find.byType(AppIcon),
                  )
                  .first,
            )
            .icon!;
        expect(glyph('c2'), CategoryIcons.forKey('utensils'));
        expect(glyph('gifts'), CategoryIcons.forKey('gift'));
        expect(_byKey('categoryLabelDot'), findsNothing);
        // The names start on one line, the repères on another.
        expect(
          tester.getTopLeft(find.text('Cadeaux')).dx,
          tester.getTopLeft(find.text('Alimentation')).dx,
        );
        expect(
          tester.getTopLeft(_byKey('dashboardHabitMeter-c2')).dx,
          tester.getTopLeft(_byKey('dashboardHabitMeter-c5')).dx,
        );
      },
    );

    testWidgets('a tap names the row\'s category', (tester) async {
      final taps = <String?>[];
      await _pump(tester, specHabits(), onTap: taps.add);

      await tester.tap(_byKey('dashboardHabitRow-c5'));
      expect(taps, ['c5']);
    });

    testWidgets('renders in en', (tester) async {
      await _pump(
        tester,
        specHabits(daysElapsed: 14),
        locale: const Locale('en'),
      );

      expect(find.text('Compared with your habits'), findsOneWidget);
      expect(
        tester.widget<Text>(_byKey('dashboardHabitsTotal')).data,
        '${_money(10299, locale: 'en')} more than your average',
      );
      expect(_money(10299, locale: 'en'), '€102.99');
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('12-month average'), findsOneWidget);
      expect(find.text('May'), findsOneWidget);
      expect(find.text('Gap'), findsOneWidget);
      expect(find.text('No spending in the previous months'), findsOneWidget);
      expect(
        find.text(
          'May is not over: these amounts compare 14 days with a full month.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('DashboardHabitsBlock', () {
    testWidgets('a failure stays in the block, with « Réessayer »', (
      tester,
    ) async {
      await _pump(tester, specHabits(), fails: true);

      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(_byKey('dashboardHabitsRetryButton'), findsOneWidget);
    });
  });
}
