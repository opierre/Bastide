import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/core/widgets/app_checkbox.dart';
import 'package:bastide/core/widgets/note_line.dart';
import 'package:bastide/features/simulator/application/simulator_controller.dart';
import 'package:bastide/features/simulator/presentation/simulator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/simulator_fixtures.dart';
import '../../support/pump_panel.dart';

Widget _wrap(
  FakeApi api, {
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) {
  return panelApp(
    const Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SimulatorTopBarActions(),
          Expanded(child: SimulatorScreen()),
        ],
      ),
    ),
    api: api,
    locale: locale,
    theme: theme,
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

Future<void> _load(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Lets the debounce elapse, the compute land, and any menu or dialog settle.
/// Never `pumpAndSettle`: the focused field's cursor blinks forever.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump(
    SimulatorController.debounce + const Duration(milliseconds: 50),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _typeFrame(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('simulatorPrice')), '320000');
  await tester.enterText(
    find.byKey(const Key('simulatorDownPayment')),
    '40000',
  );
  await tester.enterText(find.byKey(const Key('simulatorFees')), '4500');
  await tester.enterText(find.byKey(const Key('simulatorRate')), '3,25');
  await tester.enterText(find.byKey(const Key('simulatorInsurance')), '32');
  await _settle(tester);
}

/// Scrolls a scenario row into the inputs pane's viewport, then taps it: at
/// 900 px the pane shows only its first rows, as a user would find it.
Future<void> _tapRow(
  WidgetTester tester,
  String id, {
  bool warnIfMissed = true,
}) async {
  final row = find.byKey(Key('scenarioRow-$id'));
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row, warnIfMissed: warnIfMissed);
}

List<Map<String, dynamic>> _threeScenarios() => [
  scenarioJson(),
  scenarioJson(id: 's2', label: 'Lyon 7e, 350\u00A0k€'),
  scenarioJson(id: 's3', label: 'Lyon 8e, 290\u00A0k€'),
];

/// The scenarios endpoints over [scenarios]: saving adds one, deleting
/// removes it. A computation without a price answers no cost over price.
FakeApi _api(List<Map<String, dynamic>> scenarios) => FakeApi()
  ..reply('GET', '/mortgages/summary', householdJson())
  ..on('GET', '/simulations', (_) => scenarios)
  ..on(
    'POST',
    '/simulations/compute',
    (call) => call.json['property_price_minor'] == null
        ? resultJson(costOverPriceBps: null)
        : resultJson(),
  )
  ..on('POST', '/simulations', (call) {
    final saved = {
      ...scenarioJson(id: 's9', label: call.json['label'] as String),
      ...call.json,
    };
    scenarios.add(saved);
    return saved;
  })
  ..on('DELETE', '/simulations/:id', (call) {
    scenarios.removeWhere((scenario) => scenario['id'] == call.params['id']);
    return null;
  });

void main() {
  late FakeApi api;

  setUp(() => api = _api(_threeScenarios()));

  testWidgets('saving names the inputs on the place, price pattern, even '
      'over the reference', (tester) async {
    _useDesktopSurface(tester);
    api = _api([])
      ..reply(
        'POST',
        '/simulations/compute',
        resultJson(
          debtRatioBps: 6358,
          withinRatio: false,
          maxBorrowableMinor: 2080983,
          availableInstalmentMinor: 10375,
        ),
      );
    await tester.pumpWidget(_wrap(api));
    await _load(tester);

    final saveButton = find.byKey(const Key('simulatorSaveButton'));
    expect(tester.widget<AppButton>(saveButton).onPressed, isNull);

    await _typeFrame(tester);
    expect(tester.widget<AppButton>(saveButton).onPressed, isNotNull);

    await tester.tap(saveButton);
    await _settle(tester);

    final nameField = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('saveScenarioName')),
        matching: find.byType(EditableText),
      ),
    );
    expect(nameField.controller.text, ', 320\u00A0k€');
    expect(nameField.controller.selection.baseOffset, 0);

    await tester.enterText(
      find.byKey(const Key('saveScenarioName')),
      'Lyon 3e, 320\u00A0k€',
    );
    await tester.tap(find.byKey(const Key('saveScenarioSubmit')));
    await _settle(tester);

    expect(api.lastBody('POST', '/simulations'), {
      'label': 'Lyon 3e, 320\u00A0k€',
      'property_price_minor': 32000000,
      'down_payment_minor': 4000000,
      'principal_minor': 28450000,
      'annual_rate_bps': 325,
      'insurance_monthly_minor': 3200,
      'term_months': 300,
      'upfront_fees_minor': 450000,
    });
    expect(find.byKey(const Key('saveScenarioName')), findsNothing);
    expect(_text(tester, 'scenarioName-s9'), 'Lyon 3e, 320\u00A0k€');
  });

  for (final (locale, typed, name) in const [
    (Locale('fr'), '1234567,89', '1 234,568 k€'),
    (Locale('en'), '1234567.89', '€1,234.568k'),
  ]) {
    testWidgets('the live row names its price in thousands, rounded to the '
        'unit (${locale.languageCode})', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(api, locale: locale));
      await _load(tester);

      await tester.enterText(find.byKey(const Key('simulatorPrice')), typed);
      await _settle(tester);

      expect(_text(tester, 'scenarioName-live'), name);
    });
  }

  testWidgets('opening a saved scenario fills the form, closes the comparison '
      'and recomputes, and later edits leave the scenario as saved', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    // Borrowed amount typed by hand: price - down payment + fees is 230 900.
    final saved = {
      ...scenarioJson(),
      'principal_minor': 22000000,
      'annual_rate_bps': 310,
      'insurance_monthly_minor': 2500,
      'term_months': 240,
    };
    api = _api([saved, scenarioJson(id: 's2')]);
    await tester.pumpWidget(_wrap(api));
    await _load(tester);
    await _typeFrame(tester);

    String field(String key) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text
        .replaceAll(RegExp(r'\s'), '');
    Future<void> open() async {
      final menu = find.byKey(const Key('scenarioMenu-s1'));
      await tester.ensureVisible(menu);
      await tester.pump();
      await tester.tap(menu);
      await _settle(tester);
      await tester.tap(find.text('Ouvrir'));
      await _settle(tester);
    }

    void expectSavedTerms() {
      expect(field('simulatorPrice'), '265000');
      expect(field('simulatorDownPayment'), '40000');
      expect(field('simulatorFees'), '3900');
      expect(field('simulatorPrincipal'), '220000');
      expect(field('simulatorRate'), '3,10');
      expect(field('simulatorInsurance'), '25');
      expect(_text(tester, 'simulatorTermValue'), contains('240'));
    }

    await _tapRow(tester, 's2');
    await _settle(tester);
    await tester.tap(find.byKey(const Key('scenarioCompareButton')));
    await _settle(tester);
    expect(find.byKey(const Key('compareTitle')), findsOneWidget);

    await open();

    expect(find.byKey(const Key('compareTitle')), findsNothing);
    expectSavedTerms();
    expect(api.lastBody('POST', '/simulations/compute'), {
      'property_price_minor': 26500000,
      'down_payment_minor': 4000000,
      'principal_minor': 22000000,
      'annual_rate_bps': 310,
      'insurance_monthly_minor': 2500,
      'term_months': 240,
      'upfront_fees_minor': 390000,
      'include_existing_loans': false,
    });

    // The typed amount outlives an edit of the rate.
    await tester.enterText(find.byKey(const Key('simulatorRate')), '4,00');
    await _settle(tester);
    expect(field('simulatorPrincipal'), '220000');
    await tester.enterText(find.byKey(const Key('simulatorPrice')), '300000');
    await _settle(tester);
    expect(_text(tester, 'scenarioName-live'), '300\u00A0k€');
    expect(_text(tester, 'scenarioSub-s1'), contains('3,10'));

    await open();
    expectSavedTerms();
  });

  testWidgets('delete removes a saved row at once, with no confirmation', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(api));
    await _load(tester);

    await tester.tap(find.byKey(const Key('scenarioMenu-s1')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('scenarioDelete-s1')));
    await _settle(tester);

    expect(api.callsTo('DELETE', '/simulations/s1'), hasLength(1));
    expect(find.byKey(const Key('scenarioRow-s1')), findsNothing);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('compare takes three with the live row, then disables the rest '
      'and says how to free a slot', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(api));
    await _load(tester);
    await _typeFrame(tester);

    AppButton compare() => tester.widget<AppButton>(
      find.byKey(const Key('scenarioCompareButton')),
    );

    expect(compare().onPressed, isNull);
    await _tapRow(tester, 'live');
    await _settle(tester);
    expect(compare().onPressed, isNotNull);

    await _tapRow(tester, 's1');
    await _tapRow(tester, 's2');
    await _settle(tester);

    expect(find.text('Comparer (3/3)'), findsOneWidget);
    expect(compare().onPressed, isNotNull);
    await tester.ensureVisible(find.byKey(const Key('scenarioRow-s3')));
    await tester.pump();
    expect(
      tester
          .widget<AppCheckbox>(find.byKey(const Key('scenarioCheck-s3')))
          .onChanged,
      isNull,
    );
    expect(
      tester.widget<NoteLine>(find.byKey(const Key('scenarioNote'))).text,
      'Trois scénarios au plus. Décochez-en un pour ajouter Lyon 8e, 290\u00A0k€.',
    );

    // A fourth check is ignored rather than swapped in.
    await _tapRow(tester, 's3', warnIfMissed: false);
    await _settle(tester);
    expect(find.text('Comparer (3/3)'), findsOneWidget);
  });

  testWidgets('prints the scenarios and the comparison in English', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    api.reply(
      'POST',
      '/simulations/compute',
      resultJson(
        debtRatioBps: null,
        withinRatio: null,
        maxBorrowableMinor: null,
        availableInstalmentMinor: null,
      ),
    );
    await tester.pumpWidget(_wrap(api, locale: const Locale('en')));
    await _load(tester);

    await _tapRow(tester, 's1');
    await _tapRow(tester, 's2');
    await _settle(tester);
    expect(find.text('Compare (2/3)'), findsOneWidget);
    expect(find.text('Saved scenarios'), findsOneWidget);

    await tester.tap(find.byKey(const Key('scenarioCompareButton')));
    await _settle(tester);

    expect(_text(tester, 'compareTitle'), 'Comparing 2 scenarios');
    expect(find.text('Indicative APR'), findsOneWidget);
    expect(find.text('With current loans'), findsOneWidget);
    expect(_text(tester, 'compare-ratio-s1'), '—');
    expect(
      find.descendant(
        of: find.byKey(const Key('compareFoot')),
        matching: find.text(
          'No known income, so no debt ratio · HCSF reference 35%. An '
          'indicative reading that binds no lender.',
        ),
      ),
      findsOneWidget,
    );
  });
}
