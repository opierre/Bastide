import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/router/routes.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/features/simulator/application/simulator_controller.dart';
import 'package:bastide/features/simulator/presentation/simulator_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_api.dart';
import '../../support/simulator_fixtures.dart';
import '../../support/pump_panel.dart';

/// What reaches `POST /simulations/compute` for the frame's terms.
const _frameBody = {
  'principal_minor': 28450000,
  'annual_rate_bps': 325,
  'insurance_monthly_minor': 3200,
  'term_months': 300,
  'upfront_fees_minor': 450000,
  'property_price_minor': 32000000,
  'down_payment_minor': 4000000,
  'include_existing_loans': false,
};

/// The frame's over-reference reading: existing loans counted.
Map<String, dynamic> _overLimitJson() => resultJson(
  debtRatioBps: 6358,
  withinRatio: false,
  maxBorrowableMinor: 2080983,
  availableInstalmentMinor: 10375,
);

/// The computations sent for exactly the frame's terms.
int _frameComputes(FakeApi api) => api
    .callsTo('POST', '/simulations/compute')
    .where((call) => mapEquals(call.json, _frameBody))
    .length;

String _money(int amountMinor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(amountMinor, currency: 'EUR');

Widget _wrap(
  FakeApi api, {
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) {
  return routedPanelApp(
    GoRouter(
      initialLocation: AppRoutes.simulations,
      routes: [
        GoRoute(
          path: AppRoutes.simulations,
          builder: (context, state) => const Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SimulatorTopBarActions(),
                Expanded(child: SimulatorScreen()),
              ],
            ),
          ),
        ),
        // Prints the location it was opened at, so a test can tell the
        // Revenu déclaré deep link from a plain visit.
        GoRoute(
          path: AppRoutes.settings,
          builder: (context, state) => Scaffold(
            body: Text(state.uri.toString(), key: const Key('settingsRoute')),
          ),
        ),
      ],
    ),
    api: api,
    locale: locale,
    theme: theme,
  );
}

/// The 1440×900 desktop frame the design targets.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

/// Lets the load finish without settling: the price field's cursor blinks.
Future<void> _load(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Lets the debounce elapse and the compute answer land.
Future<void> _settleCompute(WidgetTester tester) async {
  await tester.pump(
    SimulatorController.debounce + const Duration(milliseconds: 50),
  );
  await tester.pump();
}

/// Types the frame's simulation, the rate with a French comma.
Future<void> _typeFrame(WidgetTester tester, {String rate = '3,25'}) async {
  await tester.enterText(find.byKey(const Key('simulatorPrice')), '320000');
  await tester.enterText(
    find.byKey(const Key('simulatorDownPayment')),
    '40000',
  );
  await tester.enterText(find.byKey(const Key('simulatorFees')), '4500');
  await tester.enterText(find.byKey(const Key('simulatorRate')), rate);
  await tester.enterText(find.byKey(const Key('simulatorInsurance')), '32');
  await _settleCompute(tester);
}

RepereTone _tone(WidgetTester tester, String key) =>
    tester.widget<RepereMeter>(find.byKey(Key(key))).tone;

void main() {
  late FakeApi api;

  setUp(() {
    api = FakeApi()
      ..reply('GET', '/mortgages/summary', householdJson())
      ..reply('GET', '/simulations', <Object>[])
      ..reply('POST', '/simulations/compute', resultJson());
  });

  void stubCompute(Object Function(bool include) answer) {
    api.on('POST', '/simulations/compute', (call) {
      final value = answer(call.json['include_existing_loans'] as bool);
      if (value is ApiFailure) throw value;
      return value;
    });
  }

  testWidgets('an empty field shows its unit before it is clicked', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(api));
    await _load(tester);

    // A unit faded out until the field is focused is in the tree but unseen.
    void expectUnitShown(String key, String unit) {
      final text = find.descendant(
        of: find.byKey(Key(key)),
        matching: find.text(unit),
      );
      expect(text, findsOneWidget);
      final faded = find.ancestor(
        of: text,
        matching: find.byWidgetPredicate(
          (widget) => widget is AnimatedOpacity && widget.opacity == 0,
        ),
      );
      expect(faded, findsNothing);
    }

    expectUnitShown('simulatorDownPayment', 'EUR');
    expectUnitShown('simulatorRate', '%');
  });

  testWidgets('typing updates the live result and saves nothing', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(api));
    await _load(tester);

    await _typeFrame(tester);

    // The comma-typed rate reached the engine as 325 bps, and the borrowed
    // amount as its price + fees − down payment default.
    expect(_frameComputes(api), 1);
    expect(api.callsTo('POST', '/simulations'), isEmpty);
    expect(_text(tester, 'resultInstalment'), _money(141841));
    expect(_text(tester, 'resultCost'), _money(14552300));
    expect(find.text('calculé : prix − apport + frais'), findsOneWidget);
    expect(find.text('284 500'.replaceAll(' ', ' ')), findsOneWidget);
  });

  testWidgets('over the reference only the ratio repère and the status text '
      'change, and nothing is blocked', (tester) async {
    _useDesktopSurface(tester);
    stubCompute((include) => include ? _overLimitJson() : resultJson());
    await tester.pumpWidget(_wrap(api));
    await _load(tester);
    await _typeFrame(tester);

    expect(find.byKey(const Key('hcsfOverStatus')), findsNothing);
    expect(_tone(tester, 'hcsfRatioGauge'), RepereTone.normal);
    final instalmentCaption = _text(tester, 'resultInstalmentCaption');

    await tester.tap(find.byKey(const Key('simulatorIncludeExisting')));
    await _settleCompute(tester);

    expect(find.byKey(const Key('hcsfOverStatus')), findsOneWidget);
    expect(_tone(tester, 'hcsfRatioGauge'), RepereTone.over);
    expect(_tone(tester, 'hcsfTermGauge'), RepereTone.normal);
    // The summary line never depends on the toggle.
    expect(_text(tester, 'resultInstalment'), _money(141841));
    expect(_text(tester, 'resultInstalmentCaption'), instalmentCaption);
    expect(_text(tester, 'hcsfRatioValue'), startsWith('63,6'));
    expect(
      _text(tester, 'hcsfRatioCaption'),
      '${_money(292466)} (${_money(141841)} + crédits actuels '
      '${_money(150625)}) sur un revenu déclaré de ${_money(460000)}',
    );
    expect(
      _text(tester, 'hcsfCapacityCaption'),
      startsWith('Vos crédits actuels laissent '),
    );
    expect(
      _text(tester, 'hcsfCapacityCaption'),
      endsWith('C’est ce qui limite la capacité, pas le bien visé.'),
    );
    expect(find.byKey(const Key('hcsfCaveat')), findsOneWidget);

    // Still a reading: the form keeps taking input.
    await tester.enterText(find.byKey(const Key('simulatorRate')), '3,40');
    await _settleCompute(tester);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('simulatorRate')),
              matching: find.byType(TextField),
            ),
          )
          .enabled,
      isNot(false),
    );
  });

  testWidgets('a degenerate loan is explained under the rate', (tester) async {
    _useDesktopSurface(tester);
    stubCompute(
      (_) => const ApiFailure(code: 'MORTGAGE_NON_AMORTIZING', message: 'no'),
    );
    await tester.pumpWidget(_wrap(api));
    await _load(tester);
    await _typeFrame(tester, rate: '99');

    expect(
      find.text(
        "À ce taux, l’échéance ne rembourse pas le capital : baissez le taux "
        'ou allongez la durée.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('simulatorComputeError')), findsNothing);
    expect(_text(tester, 'resultInstalment'), '—');
  });

  testWidgets('hovering a year of the projection names its capital and '
      'interest', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(api));
    await _load(tester);
    await _typeFrame(tester);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    // Anywhere in the year's column, not only on its bar.
    final column = tester.getRect(find.byKey(const Key('projectionSlot-0')));
    await mouse.moveTo(column.topCenter + const Offset(0, 4));
    await tester.pump();

    final card = tester
        .widget<RichText>(
          find.descendant(
            of: find.byKey(const Key('projectionTooltip')),
            matching: find.byType(RichText),
          ),
        )
        .text
        .toPlainText();
    expect(card, contains('2026'));
    expect(card, contains(_money(493322)));
    expect(card, contains(_money(616000)));

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.byKey(const Key('projectionTooltip')), findsNothing);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    _useDesktopSurface(tester);
    var offline = true;
    api.on('GET', '/mortgages/summary', (_) {
      if (offline) {
        throw const ApiFailure(code: 'UNKNOWN_ERROR', message: 'boom');
      }
      return householdJson();
    });
    await tester.pumpWidget(_wrap(api));
    // Riverpod retries a failed build with a backoff before settling on the
    // error; let those retries run out.
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(seconds: 10));
    }

    expect(
      _text(tester, 'simulatorErrorText'),
      'Impossible de charger le simulateur.',
    );
    offline = false;
    await tester.tap(find.byKey(const Key('simulatorRetryButton')));
    await _load(tester);

    expect(find.byKey(const Key('simulatorForm')), findsOneWidget);
  });

  testWidgets('prints the same simulation in English', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(api, locale: const Locale('en')));
    await _load(tester);
    await _typeFrame(tester, rate: '3.25');

    expect(_frameComputes(api), 1);
    expect(_text(tester, 'resultInstalment'), _money(141841, locale: 'en'));
    expect(_text(tester, 'resultInstalment'), '€1,418.41');
    expect(_text(tester, 'resultTaeg'), '3.67%');
    expect(_text(tester, 'resultInstalmentLabel'), 'Monthly instalment');
    expect(_text(tester, 'resultTaegLabel'), 'Indicative APR');
    expect(
      _text(tester, 'simulatorTermValue'),
      '25\u00A0years · 300\u00A0months',
    );
    expect(
      _text(tester, 'hcsfRatioCaption'),
      '€1,418.41 against a declared income of €4,600.00',
    );
  });
}
