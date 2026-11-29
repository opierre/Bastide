import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/date_field.dart';
import 'package:bastide/features/networth/application/networth_controller.dart';
import 'package:bastide/features/networth/domain/networth_summary.dart';
import 'package:bastide/features/networth/presentation/networth_screen.dart';
import 'package:bastide/features/networth/presentation/networth_series_chart.dart';
import 'package:bastide/features/properties/application/properties_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/networth_fixtures.dart';
import '../../support/properties_fixtures.dart';

Widget _wrap(
  NetWorthSummary summary, {
  Locale locale = const Locale('fr'),
  FakeDeclaredBalancesController? declared,
}) {
  return ProviderScope(
    overrides: [
      networthControllerProvider.overrideWith(
        () => FakeNetworthController(summary: summary),
      ),
      declaredBalancesControllerProvider.overrideWith(
        () => declared ?? FakeDeclaredBalancesController(),
      ),
      propertiesControllerProvider.overrideWith(
        () => FakePropertiesController(
          initialProperties: [testProperty(), testStudio()],
        ),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: NetworthScreen()),
    ),
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  testWidgets('the series draws the API months with their range', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(testNetworthSummary()));
    await tester.pumpAndSettle();

    final plot = tester.widget<NetworthSeriesPlot>(
      find.byKey(const Key('networthSeriesPlot')),
    );
    expect(plot.months, hasLength(12));
    expect(plot.values.last, 28267079);
    expect(_text(tester, 'networthSeriesRange'), 'juin 2025 – mai 2026');
  });

  group('declared history', () {
    final entries = [
      DeclaredBalance(
        month: DateTime(2024, 11),
        amountMinor: -15000,
        currency: 'EUR',
        superseded: false,
      ),
      DeclaredBalance(
        month: DateTime(2025, 6),
        amountMinor: 812345,
        currency: 'EUR',
        superseded: true,
      ),
    ];

    Future<FakeDeclaredBalancesController> open(
      WidgetTester tester, {
      Object? writeError,
      Locale locale = const Locale('fr'),
    }) async {
      _useDesktopSurface(tester);
      final declared = FakeDeclaredBalancesController(
        entries: entries,
        writeError: writeError,
      );
      await tester.pumpWidget(
        _wrap(testNetworthSummary(), declared: declared, locale: locale),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('networthDeclaredOpen')));
      await tester.pumpAndSettle();
      return declared;
    }

    testWidgets('saves a month and its total, negative allowed', (
      tester,
    ) async {
      final declared = await open(tester);

      await tester.enterText(find.byKey(const Key('declaredMonth')), '03/2025');
      await tester.enterText(
        find.byKey(const Key('declaredAmount')),
        '-1234,56',
      );
      await tester.tap(find.byKey(const Key('declaredSave')));
      await tester.pumpAndSettle();

      expect(declared.declaredWrites, [(DateTime(2025, 3), -123456)]);
      expect(find.byKey(const Key('declaredRow-03/2025')), findsOneWidget);
    });

    testWidgets('a malformed or running month never reaches the API', (
      tester,
    ) async {
      final declared = await open(tester);

      await tester.enterText(find.byKey(const Key('declaredMonth')), '13/2025');
      await tester.enterText(find.byKey(const Key('declaredAmount')), '100');
      await tester.tap(find.byKey(const Key('declaredSave')));
      await tester.pumpAndSettle();
      expect(find.text('Saisissez un mois au format MM/AAAA.'), findsOneWidget);

      final now = DateTime.now();
      await tester.enterText(
        find.byKey(const Key('declaredMonth')),
        formatMonthInput(DateTime(now.year, now.month)),
      );
      await tester.tap(find.byKey(const Key('declaredSave')));
      await tester.pumpAndSettle();
      expect(
        find.text('Seul un mois terminé peut être déclaré.'),
        findsOneWidget,
      );
      expect(declared.declaredWrites, isEmpty);
    });

    testWidgets('edit loads a month into the form, delete removes it', (
      tester,
    ) async {
      final declared = await open(tester);

      await tester.tap(find.byKey(const Key('declaredEdit-11/2024')));
      await tester.pump();
      expect(find.text('11/2024'), findsOneWidget);

      await tester.tap(find.byKey(const Key('declaredDelete-11/2024')));
      await tester.pumpAndSettle();
      expect(declared.removed, [DateTime(2024, 11)]);
      expect(find.byKey(const Key('declaredRow-11/2024')), findsNothing);
    });
  });
}
