import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/state_views.dart';
import 'package:bastide/features/dashboard/application/dashboard_habits_provider.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import 'package:bastide/features/dashboard/presentation/category_habits.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/dashboard_fixtures.dart';

class MockApiClient extends Mock implements ApiClient {}

String _money(int minor, {String locale = 'fr'}) =>
    formatAmount(amountMinor: minor, currency: 'EUR', locale: locale);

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

Future<void> _pump(
  WidgetTester tester,
  DashboardHabits habits, {
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  double height = 420,
  ValueChanged<String?>? onTap,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            // Half the content width of the 1440 px frame.
            width: 556,
            height: height,
            child: CategoryHabits(
              habits: habits,
              onCategoryTap: onTap ?? (_) {},
            ),
          ),
        ),
      ),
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

    testWidgets('a category without history says so, after the gaps', (
      tester,
    ) async {
      await _pump(tester, specHabits());

      expect(_byKey('dashboardHabitMeter-gifts'), findsNothing);
      final note = tester.widget<Text>(_byKey('dashboardHabitNoHistory-gifts'));
      expect(note.data, 'Aucune dépense sur les mois précédents');
      expect(note.style?.color, AppColors.dark.textTertiary);
      expect(tester.widget<Text>(_byKey('dashboardHabitGap-gifts')).data, '—');
      expect(_rowIds(tester).last, 'gifts');
    });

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
    Future<void> pumpBlock(
      WidgetTester tester,
      Future<DashboardHabits> Function() load,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [dashboardHabitsProvider.overrideWith((ref) => load())],
          child: MaterialApp(
            locale: const Locale('fr'),
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 556,
                height: 300,
                child: DashboardHabitsBlock(onCategoryTap: (_, _) {}),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('a failure stays in the block, with « Réessayer »', (
      tester,
    ) async {
      await pumpBlock(
        tester,
        () => Future<DashboardHabits>.error(
          const ApiFailure(code: 'INTERNAL', message: 'boom'),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(_byKey('dashboardHabitsRetryButton'), findsOneWidget);
    });
  });
}
