import 'package:bastide/core/clock/clock_provider.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/features/networth/domain/networth_summary.dart';
import 'package:bastide/features/networth/presentation/networth_screen.dart';
import 'package:bastide/features/networth/presentation/networth_series_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/networth_api.dart';

import '../../support/networth_fixtures.dart';
import '../../support/properties_fixtures.dart';
import '../../support/pump_panel.dart';

/// Today in these stories, unless one pins its own.
final _today = DateTime(2026, 5, 14);

Widget _wrap(
  NetWorthSummary summary, {
  Locale locale = const Locale('fr'),
  NetworthApi? networth,
  DateTime? today,
}) {
  final api = networth?.api ?? FakeApi();
  networth ?? NetworthApi(api, summary: summary);
  PropertiesApi(api, properties: [testProperty(), testStudio()]);
  return panelApp(
    const Scaffold(body: NetworthScreen()),
    api: api,
    locale: locale,
    overrides: [clockProvider.overrideWithValue(() => today ?? _today)],
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// A vertical line on the plot: the hovered point's guide, the only one a
/// line chart draws.
final _verticalGuide = paints
  ..something(
    (method, args) =>
        method == #drawLine &&
        (args[0] as Offset).dx == (args[1] as Offset).dx &&
        (args[0] as Offset).dy != (args[1] as Offset).dy,
  );

RenderObject _plotPaint(WidgetTester tester) => tester.renderObject(
  find
      .descendant(
        of: find.byKey(const Key('networthSeriesPlot')),
        matching: find.byType(CustomPaint),
      )
      .first,
);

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

  testWidgets('hovering near a month names its net worth under a guide', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(testNetworthSummary()));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(_plotPaint(tester), isNot(_verticalGuide));
    // Past the last point, over the plot's top: the nearest month answers.
    final last = tester.getRect(find.byKey(const Key('networthSeriesSlot-11')));
    await mouse.moveTo(last.topRight + const Offset(-1, 4));
    await tester.pump();

    final card = tester
        .widget<RichText>(
          find.descendant(
            of: find.byKey(const Key('networthSeriesTooltip')),
            matching: find.byType(RichText),
          ),
        )
        .text
        .toPlainText();
    expect(card, contains('Mai 2026'));
    expect(
      card,
      contains(AppFormats.forLocale('fr').money(28267079, currency: 'EUR')),
    );
    expect(_plotPaint(tester), _verticalGuide);

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.byKey(const Key('networthSeriesTooltip')), findsNothing);
    expect(_plotPaint(tester), isNot(_verticalGuide));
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

    Future<NetworthApi> open(
      WidgetTester tester, {
      bool failDeclare = false,
      Locale locale = const Locale('fr'),
      DateTime? today,
    }) async {
      _useDesktopSurface(tester);
      final declared = NetworthApi(
        FakeApi(),
        summary: testNetworthSummary(),
        declared: entries,
        failDeclare: failDeclare,
      );
      await tester.pumpWidget(
        _wrap(
          testNetworthSummary(),
          networth: declared,
          locale: locale,
          today: today,
        ),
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

      expect(declared.declaredWrites, [('2025-03', -123456)]);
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

      await tester.enterText(find.byKey(const Key('declaredMonth')), '05/2026');
      await tester.tap(find.byKey(const Key('declaredSave')));
      await tester.pumpAndSettle();
      expect(
        find.text('Seul un mois terminé peut être déclaré.'),
        findsOneWidget,
      );
      expect(declared.declaredWrites, isEmpty);
    });

    for (final (label, today, closed) in [
      ('on its last evening', DateTime(2026, 5, 31, 23, 59), false),
      ('the next morning', DateTime(2026, 6, 1, 0, 1), true),
    ]) {
      testWidgets('a month can be declared once it ends: May, $label', (
        tester,
      ) async {
        final declared = await open(tester, today: today);

        await tester.enterText(
          find.byKey(const Key('declaredMonth')),
          '05/2026',
        );
        await tester.enterText(find.byKey(const Key('declaredAmount')), '100');
        await tester.tap(find.byKey(const Key('declaredSave')));
        await tester.pumpAndSettle();

        expect(
          find.text('Seul un mois terminé peut être déclaré.'),
          closed ? findsNothing : findsOneWidget,
        );
        expect(declared.declaredWrites, closed ? [('2026-05', 10000)] : []);
      });
    }

    testWidgets('edit loads a month into the form, delete removes it', (
      tester,
    ) async {
      final declared = await open(tester);

      await tester.tap(find.byKey(const Key('declaredEdit-11/2024')));
      await tester.pump();
      expect(find.text('11/2024'), findsOneWidget);

      await tester.tap(find.byKey(const Key('declaredDelete-11/2024')));
      await tester.pumpAndSettle();
      expect(declared.removed, ['2024-11']);
      expect(find.byKey(const Key('declaredRow-11/2024')), findsNothing);
    });
  });
}
