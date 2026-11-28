import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/core/widgets/chart_scale.dart';
import 'package:bastide/core/widgets/date_field.dart';
import 'package:bastide/features/networth/application/networth_controller.dart';
import 'package:bastide/features/networth/domain/networth_summary.dart';
import 'package:bastide/features/networth/presentation/networth_screen.dart';
import 'package:bastide/features/networth/presentation/networth_series_chart.dart';
import 'package:bastide/features/properties/application/properties_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:bastide/core/widgets/app_tooltip.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/networth_fixtures.dart';
import '../../support/properties_fixtures.dart';
import '../../support/tooltip_finder.dart';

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

/// The text of a [NoteLine] found by its key.
String? _noteText(WidgetTester tester, String key) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
    )
    .data;

/// Whether [box] covers any point of [points] or any stretch of the line
/// joining them, sampled every pixel or so.
bool _touchesLine(Rect box, List<Offset> points) {
  for (var i = 0; i < points.length; i++) {
    if (box.contains(points[i])) return true;
    if (i == 0) continue;
    final a = points[i - 1];
    final b = points[i];
    final steps = (b - a).distance.ceil();
    for (var s = 0; s <= steps; s++) {
      if (box.contains(Offset.lerp(a, b, s / steps)!)) return true;
    }
  }
  return false;
}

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

  testWidgets(
    'the range switch reads widest first, its caption centred on it',
    (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(testNetworthSummary()));
      await tester.pumpAndSettle();

      double left(String key) => tester.getCenter(find.byKey(Key(key))).dx;
      expect(
        left('networthRangeAll'),
        lessThan(left('networthRangeThreeYears')),
      );
      expect(
        left('networthRangeThreeYears'),
        lessThan(left('networthRangeYear')),
      );

      expect(
        tester.getCenter(find.byKey(const Key('networthSeriesRange'))).dy,
        closeTo(
          tester.getCenter(find.byKey(const Key('networthRangeSwitch'))).dy,
          0.5,
        ),
      );
    },
  );

  testWidgets('hovering a month names its net worth clear of its point', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(testNetworthSummary()));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    final slot = find.byKey(const Key('networthSeriesSlot-11'));
    await gesture.moveTo(tester.getCenter(slot));
    // Shown at once, as the other charts' cards are: no Tooltip delay.
    await tester.pump();

    final card = find.byKey(const Key('networthSeriesTooltip'));
    expect(card, findsOneWidget);
    expect(find.byType(AppTooltip), findsNothing);
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining(
          'Mai 2026\n282 670,79 €',
          findRichText: true,
        ),
      ),
      findsOneWidget,
    );

    // Mirrors the painter: twelve contiguous months spread across the plot,
    // right of the value gutter, inset by the current dot, above the
    // month axis. The card keeps off the line and off the axis.
    final chart = tester.getRect(find.byKey(const Key('networthSeriesPlot')));
    final plot = Rect.fromLTRB(
      chart.left + AppChart.valueGutter,
      chart.top + AppChart.dotReach,
      chart.right - AppChart.dotReach,
      chart.bottom - AppChart.axisHeight,
    );
    final values = tester
        .widget<NetworthSeriesPlot>(find.byKey(const Key('networthSeriesPlot')))
        .values;
    final scale = ChartScale.of(values, intervals: 2, minStep: 100);
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          plot.left + plot.width * i / (values.length - 1),
          scale.y(values[i], plot),
        ),
    ];
    final cardRect = tester.getRect(card);
    expect(_touchesLine(cardRect, points), isFalse);
    expect(cardRect.bottom, lessThanOrEqualTo(plot.bottom));
    expect(chart.contains(cardRect.topLeft), isTrue);

    await gesture.moveTo(Offset.zero);
    await tester.pump();
    expect(card, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hovering another month moves the card to it', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(testNetworthSummary()));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(
      tester.getCenter(find.byKey(const Key('networthSeriesSlot-0'))),
    );
    await tester.pump();

    expect(
      find.textContaining('Juin 2025\n', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Mai 2026\n', findRichText: true), findsNothing);
  });

  testWidgets('a month the API omitted is absent, never plotted as zero', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final withGap = [
      for (final point in frameSeries())
        if (point.month != DateTime(2026, 3)) point,
    ];
    await tester.pumpWidget(_wrap(testNetworthSummary(series: withGap)));
    await tester.pumpAndSettle();

    final plot = tester.widget<NetworthSeriesPlot>(
      find.byKey(const Key('networthSeriesPlot')),
    );
    expect(plot.months, hasLength(11));
    expect(plot.months, isNot(contains(DateTime(2026, 3))));
    expect(plot.values, hasLength(11));
    expect(plot.values, isNot(contains(0)));
  });

  testWidgets(
    'the held-flat note names the oldest valuation when values are flat',
    (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(testNetworthSummary()));
      await tester.pumpAndSettle();

      expect(
        _noteText(tester, 'networthNoteHeldFlat'),
        'Les biens sont maintenus à leur valeur déclarée (estimation la plus '
        'ancienne : 12/01/2026) et ne comptent qu’à partir de leur date '
        'd’acquisition, les crédits qu’à partir de leur déblocage. Les mois '
        'sans donnée sont absents.',
      );
    },
  );

  testWidgets('the held-flat note reads in English too', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(testNetworthSummary(), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    expect(_noteText(tester, 'networthNoteHeldFlat'), contains('1/12/2026'));
    expect(_text(tester, 'networthSeriesRange'), 'June 2025 – May 2026');
  });

  testWidgets('no flat property values, no held-flat note', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(testNoPropertySummary()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('networthSeriesPlot')), findsOneWidget);
    expect(find.byKey(const Key('networthNoteHeldFlat')), findsNothing);
  });

  testWidgets('an empty series says so instead of drawing a flat line', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(testNetworthSummary(series: const [], monthDeltaMinor: null)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('networthSeriesEmpty')), findsOneWidget);
    expect(find.byKey(const Key('networthSeriesPlot')), findsNothing);
    expect(find.byKey(const Key('networthSeriesRange')), findsNothing);
  });

  group('range', () {
    NetworthSeriesPlot plot(WidgetTester tester) =>
        tester.widget<NetworthSeriesPlot>(
          find.byKey(const Key('networthSeriesPlot')),
        );

    testWidgets('opens on 12 months and widens to the whole history', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(testNetworthSummary(series: longSeries())));
      await tester.pumpAndSettle();

      expect(plot(tester).months, hasLength(12));
      expect(_text(tester, 'networthSeriesRange'), 'juin 2025 – mai 2026');

      await tester.tap(find.byKey(const Key('networthRangeThreeYears')));
      await tester.pumpAndSettle();
      expect(plot(tester).months, hasLength(30));
      expect(_text(tester, 'networthSeriesRange'), 'décembre 2023 – mai 2026');

      await tester.tap(find.byKey(const Key('networthRangeAll')));
      await tester.pumpAndSettle();
      expect(plot(tester).months, hasLength(30));
    });

    testWidgets('declared months are flagged for the dashed line', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(testNetworthSummary(series: longSeries())));
      await tester.pumpAndSettle();

      // The last 12 months are all imported: no legend to explain a dash.
      expect(plot(tester).declared, everyElement(isFalse));
      expect(find.byKey(const Key('networthLegendDeclared')), findsNothing);

      await tester.tap(find.byKey(const Key('networthRangeAll')));
      await tester.pumpAndSettle();
      expect(plot(tester).declared.where((flag) => flag), hasLength(18));
      expect(find.text('Montants déclarés'), findsOneWidget);
      expect(find.text('Comptes importés'), findsOneWidget);
    });

    testWidgets('the controls read in English too', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(
          testNetworthSummary(series: longSeries()),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('networthRangeAll')));
      await tester.pumpAndSettle();

      expect(find.text('12\u00A0months'), findsOneWidget);
      expect(find.text('3\u00A0years'), findsOneWidget);
      expect(find.text('Declared totals'), findsOneWidget);
      expect(find.text('Declared history'), findsOneWidget);
    });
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

    List<String> rowKeys(WidgetTester tester) => [
      for (final widget in tester.widgetList(find.byType(Container)))
        if (widget.key case ValueKey<String>(
          :final value,
        ) when value.startsWith('declaredRow-'))
          value,
    ];

    testWidgets('a 560 px list editor whose footer only closes', (
      tester,
    ) async {
      await open(tester);

      expect(tester.getSize(find.byKey(const Key('appModalFrame'))).width, 560);
      final close = tester.widget<AppButton>(
        find.byKey(const Key('appModalClose')),
      );
      expect(close.variant, AppButtonVariant.secondary);
      expect(close.label, 'Fermer');
      expect(find.byKey(const Key('appModalCancel')), findsNothing);

      // The entry row carries the primary action, level with the inputs.
      final month = tester.getRect(find.byKey(const Key('declaredMonth')));
      final amount = tester.getRect(find.byKey(const Key('declaredAmount')));
      final save = tester.getRect(find.byKey(const Key('declaredSave')));
      expect(month.width, 130);
      expect(amount.top, month.top);
      expect(save.bottom, month.bottom);
      expect(save.left - amount.right, 16);

      // Focus lands on the entry row's first field.
      final field = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('declaredMonth')),
          matching: find.byType(EditableText),
        ),
      );
      expect(field.focusNode.hasFocus, isTrue);

      await tester.tap(find.byKey(const Key('appModalClose')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('declaredMonth')), findsNothing);
    });

    testWidgets('lists the totals newest first, the covered one dimmed', (
      tester,
    ) async {
      await open(tester);

      // A covered month keeps only delete: its figure is no longer used.
      expect(find.byKey(const Key('declaredEdit-06/2025')), findsNothing);
      expect(find.byKey(const Key('declaredDelete-06/2025')), findsOneWidget);
      expect(find.byKey(const Key('declaredEdit-11/2024')), findsOneWidget);
      final colors = AppTheme.dark.extension<AppColors>()!;
      expect(
        tester.widget<Text>(find.text('juin 2025')).style?.color,
        colors.textTertiary,
      );
      expect(
        tester.widget<Text>(find.text('nov. 2024')).style?.color,
        colors.text,
      );

      expect(rowKeys(tester), ['declaredRow-06/2025', 'declaredRow-11/2024']);
      expect(
        find.byKey(const Key('declaredSuperseded-06/2025')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('declaredSuperseded-11/2024')), findsNothing);
      expect(find.text('juin 2025'), findsOneWidget);
      expect(find.text('Couvert par vos imports'), findsOneWidget);
    });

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

    testWidgets('the month is typed with its slash put in for the user', (
      tester,
    ) async {
      await open(tester);

      await tester.enterText(find.byKey(const Key('declaredMonth')), '032025');
      expect(find.text('03/2025'), findsOneWidget);
    });

    testWidgets('the month field opens a calendar on its year view', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(findTooltip('Choisir un mois'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.initialCalendarMode, DatePickerMode.year);
      // Only an ended month can be declared: the calendar stops before this
      // one, and opens there when the field is empty.
      final now = DateTime.now();
      final lastClosed = DateTime(now.year, now.month, 0);
      expect(picker.lastDate, lastClosed);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          formatMonthInput(DateTime(lastClosed.year, lastClosed.month)),
        ),
        findsOneWidget,
      );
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

    testWidgets('a server refusal of the month shows under the field', (
      tester,
    ) async {
      await open(
        tester,
        writeError: const ApiFailure(
          code: 'DECLARED_MONTH_NOT_CLOSED',
          message: 'no',
        ),
      );

      await tester.enterText(find.byKey(const Key('declaredMonth')), '03/2025');
      await tester.enterText(find.byKey(const Key('declaredAmount')), '100');
      await tester.tap(find.byKey(const Key('declaredSave')));
      await tester.pumpAndSettle();

      expect(
        find.text('Seul un mois terminé peut être déclaré.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('appModalSaveError')), findsNothing);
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

    testWidgets('reads in English', (tester) async {
      await open(tester, locale: const Locale('en'));

      expect(find.text('Jun 2025'), findsOneWidget);
      expect(find.text('Covered by your imports'), findsOneWidget);
      expect(find.text('Accounts total'), findsOneWidget);
    });
  });
}
