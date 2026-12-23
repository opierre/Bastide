import 'package:bastide/app/text_scale_provider.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/app_icon.dart';
import 'package:bastide/core/widgets/app_table.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/features/placements/domain/investment.dart';
import 'package:bastide/features/placements/presentation/placements_screen.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/placements_api.dart';
import '../../support/placements_fixtures.dart';
import '../../support/pump_panel.dart';

String _money(int minor, {String locale = 'fr', bool signed = false}) =>
    AppFormats.forLocale(locale).money(minor, currency: 'EUR', signed: signed);

Widget _wrap(
  PlacementsApi controller, {
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  DateTime? today,
  double? textScale,
}) => panelApp(
  const Scaffold(body: PlacementsScreen()),
  locale: locale,
  theme: theme,
  overrides: [
    ...placementsOverrides(controller, today: today),
    if (textScale != null) textScaleProvider.overrideWithValue(textScale),
  ],
);

/// [_wrap] with the top bar's actions, where « Nouveau placement » lives.
Widget _wrapWithActions(PlacementsApi controller) => panelApp(
  const Scaffold(
    body: Column(
      children: [
        PlacementsTopBarActions(),
        Expanded(child: PlacementsScreen()),
      ],
    ),
  ),
  overrides: placementsOverrides(controller),
);

/// The smallest window less the sidebar and the title bar.
final _smallest = Size(
  AppSizes.windowMin.width - AppSizes.sidebar,
  AppSizes.windowMin.height - AppSizes.titleBar,
);

/// The 1440 × 900 frame less the sidebar and the title bar.
void _useSurface(WidgetTester tester, {Size size = const Size(1216, 852)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Twelve placements, three of them with an out-of-date value.
List<Investment> _longList() => [
  ...specInvestments(),
  for (var i = 4; i <= 12; i++)
    testInvestment(id: 'i$i', name: 'PEA numéro $i', valueStale: i < 6),
];

Finder _inDetails(Finder finder) => find.descendant(
  of: find.byKey(const Key('placementDetails')),
  matching: finder,
);

String _text(WidgetTester tester, String key) {
  final widget = tester.widget(find.byKey(Key(key)));
  return switch (widget) {
    Text(:final data?) => data,
    Text(:final textSpan?) => textSpan.toPlainText(),
    RichText(:final text) => text.toPlainText(),
    _ => throw StateError('$key is not text'),
  };
}

/// A mouse over the chart, and the hover card's text of the point at an
/// index once the mouse is on it.
Future<({TestGesture mouse, Future<String> Function(int index) hover})>
_chartHover(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  Future<String> hover(int index) async {
    final slot = tester.getRect(find.byKey(Key('placementSlot-$index')));
    await mouse.moveTo(slot.center);
    await tester.pump();
    return tester
        .widget<RichText>(
          find.descendant(
            of: find.byKey(const Key('placementChartTooltip')),
            matching: find.byType(RichText),
          ),
        )
        .text
        .toPlainText();
  }

  return (mouse: mouse, hover: hover);
}

void main() {
  testWidgets('the summary line, the table and the first one selected', (
    tester,
  ) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(PlacementsApi(FakeApi(), investments: specInvestments())),
    );
    await tester.pumpAndSettle();

    expect(_text(tester, 'placementsSummaryValue'), _money(5423500));
    expect(
      _text(tester, 'placementsSummaryCaption'),
      '3 placements · dernière valeur saisie le 30\u00A0avr. 2026',
    );
    expect(_text(tester, 'placementsSummaryNetPayments'), _money(4670000));
    expect(
      _text(tester, 'placementsSummaryGain'),
      _money(753500, signed: true),
    );

    for (final header in [
      'Placement',
      'Établissement',
      'Enveloppe',
      'Ouvert en',
      'Versements nets',
      'Valeur déclarée',
      'Plus-value',
      'Valeur au',
    ]) {
      expect(find.text(header), findsWidgets);
    }
    final firstRow = find.byKey(const Key('placementRow-i1'));
    for (final cell in ['Courtier Nord', 'mars 2023', '17,9\u00A0%']) {
      expect(
        find.descendant(of: firstRow, matching: find.text(cell)),
        findsOneWidget,
      );
    }
    expect(_text(tester, 'placementValue-i1'), _money(3184000));
    expect(_text(tester, 'placementGain-i1'), _money(484000, signed: true));

    expect(tester.widget<AppTableRow>(firstRow).selected, isTrue);
    expect(_inDetails(find.text('PEA')), findsOneWidget);
    expect(
      _inDetails(find.text('Courtier Nord · ouvert le 14\u00A0mars 2023')),
      findsOneWidget,
    );
    expect(_inDetails(find.text('au 30\u00A0avr. 2026')), findsOneWidget);
    expect(find.text('Saisir la valeur'), findsOneWidget);
    expect(find.text('Versement ou retrait'), findsOneWidget);

    // The PEA's two repères: its ceiling, and its age with the milestone.
    expect(
      _text(tester, 'placementCeilingValue-i1'),
      '${_money(2700000)} sur ${_money(15000000)}',
    );
    expect(_text(tester, 'placementAgeValue-i1'), '3\u00A0ans 2\u00A0mois');
    final age = tester.widget<RepereMeter>(
      find.byKey(const Key('placementAgeMeter-i1')),
    );
    expect(age.markLabel, 'repère 5\u00A0ans · mars 2028');
    expect(age.tone, RepereTone.normal);
    expect(
      find.text(
        'Avant 5\u00A0ans, un retrait clôt en principe le plan. Lecture '
        'indicative, qui ne vaut pas conseil fiscal.',
      ),
      findsOneWidget,
    );

    // The history: newest first, values unsigned, payments signed.
    expect(find.byKey(const Key('placementHistoryRow-v2')), findsOneWidget);
    expect(_inDetails(find.text('Valeur saisie')), findsNWidgets(2));
    expect(_inDetails(find.text(_money(50000, signed: true))), findsOne);
    expect(_inDetails(find.text('Versement · Ouverture')), findsOneWidget);

    expect(
      find.text(
        'Bastide ne se connecte à aucun courtier et ne télécharge aucun '
        'cours. La valeur est celle que vous recopiez depuis votre relevé. '
        'La plus-value est calculée, jamais enregistrée.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (label, gainMinor, gainBps, icon, percent) in [
    ('a gain', 753500, 1613, AppIcons.trendingUp, '16,1\u00A0%'),
    ('a loss', -373600, -800, AppIcons.trendingDown, '8,0\u00A0%'),
    ('a flat value', 0, 0, AppIcons.minus, '0,0\u00A0%'),
  ]) {
    testWidgets('$label reads as a trend under « Plus-value latente »', (
      tester,
    ) async {
      _useSurface(tester);
      await tester.pumpWidget(
        _wrap(
          PlacementsApi(
            FakeApi(),
            investments: specInvestments(),
            summary: testInvestmentSummary(
              declaredValueMinor: 4670000 + gainMinor,
              unrealisedGainMinor: gainMinor,
              gainBps: gainBps,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _text(tester, 'placementsSummaryGain'),
        _money(gainMinor, signed: true),
      );
      Finder inTrend(Finder finder) => find.descendant(
        of: find.byKey(const Key('placementsSummaryGainShare')),
        matching: finder,
      );
      expect(
        inTrend(find.byWidgetPredicate((w) => w is AppIcon && w.icon == icon)),
        findsOneWidget,
      );
      expect(inTrend(find.text(percent)), findsOneWidget);
      expect(inTrend(find.text('des versements')), findsOneWidget);
    });
  }

  testWidgets('each row, then its details, say whether it gained or lost', (
    tester,
  ) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(
        PlacementsApi(
          FakeApi(),
          investments: [
            testInvestment(),
            testInvestment(id: 'i2', name: 'CTO', lastValueMinor: 2484000),
            testInvestment(id: 'i3', name: 'PER', lastValueMinor: null),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final (id, amount, icon, percent) in [
      ('i1', 484000, AppIcons.trendingUp, '17,9\u00A0%'),
      ('i2', -216000, AppIcons.trendingDown, '8,0\u00A0%'),
    ]) {
      await tester.tap(find.byKey(Key('placementRow-$id')));
      await tester.pumpAndSettle();
      for (final gain in ['placementGain', 'placementDetailsGain']) {
        expect(_text(tester, '$gain-$id'), _money(amount, signed: true));
        Finder inTrend(Finder finder) => find.descendant(
          of: find.byKey(Key('${gain}Share-$id')),
          matching: finder,
        );
        expect(inTrend(find.text(percent)), findsOneWidget);
        expect(
          inTrend(
            find.byWidgetPredicate((w) => w is AppIcon && w.icon == icon),
          ),
          findsOneWidget,
        );
      }
    }
    expect(_text(tester, 'placementGain-i3'), '—');
    expect(find.byKey(const Key('placementGainShare-i3')), findsNothing);
  });

  testWidgets('a placement with no declared value asks for one', (
    tester,
  ) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(
        PlacementsApi(
          FakeApi(),
          investments: [
            ...specInvestments(),
            testInvestment(
              id: 'i4',
              name: 'PER Atelier',
              envelope: Envelope.per,
              lastValueMinor: null,
              paymentCeilingMinor: null,
              milestoneYears: null,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('placementRow-i4'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(_text(tester, 'placementDetailsName-i4'), 'PER Atelier');
    expect(_text(tester, 'placementDetailsValue-i4'), '—');
    expect(
      find.text('Saisissez une valeur pour voir la plus-value.'),
      findsOneWidget,
    );
  });

  testWidgets('several out-of-date values share one banner, whose action '
      'updates the first', (tester) async {
    _useSurface(tester);
    final controller = PlacementsApi(FakeApi(), investments: _longList());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    expect(
      find.text('PEE Entreprise : la valeur date de plus de quatre mois.'),
      findsOneWidget,
    );
    expect(find.text('Mettre à jour la valeur'), findsOneWidget);
    expect(find.text('et 2 autres'), findsOneWidget);

    await tester.tap(find.text('Mettre à jour la valeur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('valuationValue')), '5700');
    await tester.tap(find.byKey(const Key('valuationSubmit')));
    await tester.pumpAndSettle();
    expect(controller.valuations.single.$1, 'i3');
  });

  for (final (locale, movements) in [
    (const Locale('fr'), 'Mouvements'),
    (const Locale('en'), 'Movements'),
  ]) {
    for (final scale in [AppTextScale.large, AppTextScale.xlarge]) {
      testWidgets('in the smallest window a long list scrolls to a placement '
          'and shows its details, ${locale.languageCode} at $scale', (
        tester,
      ) async {
        _useSurface(tester, size: _smallest);
        await tester.pumpWidget(
          _wrap(
            PlacementsApi(FakeApi(), investments: _longList()),
            locale: locale,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final last = find.byKey(const Key('placementRow-i12'));
        await tester.scrollUntilVisible(
          last,
          AppSizes.tableRow,
          scrollable: find.descendant(
            of: find.byKey(const Key('placementsList')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.tap(last);
        await tester.pumpAndSettle();

        expect(_text(tester, 'placementDetailsName-i12'), 'PEA numéro 12');
        expect(find.text(movements).hitTestable(), findsOneWidget);
        // The repères sit under the chart, a scroll away.
        await tester.ensureVisible(
          find.byKey(const Key('placementMilestoneCaption-i12')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('placementMilestoneCaption-i12')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('hovering the chart names a date, its value and net payments', (
    tester,
  ) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(PlacementsApi(FakeApi(), investments: specInvestments())),
    );
    await tester.pumpAndSettle();

    final (:mouse, :hover) = await _chartHover(tester);

    // The opening: paid in, nothing declared yet.
    final opening = await hover(0);
    expect(opening, contains('14\u00A0mars 2023'));
    expect(opening, contains('Valeur —'));
    expect(opening, contains('Versements nets ${_money(2650000)}'));

    // The last declaration, after the second payment.
    final declared = await hover(3);
    expect(declared, contains('30\u00A0avr. 2026'));
    expect(declared, contains('Valeur ${_money(3184000)}'));
    expect(declared, contains('Versements nets ${_money(2700000)}'));

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.byKey(const Key('placementChartTooltip')), findsNothing);
  });

  for (final (label, today, lastIndex, lastDate) in [
    (
      'weeks after the last value, the chart holds it flat up to today',
      DateTime(2026, 6, 15),
      4,
      '15 juin 2026',
    ),
    (
      'on the day of the last value, the chart ends on it',
      DateTime(2026, 4, 30),
      3,
      '30 avr. 2026',
    ),
  ]) {
    testWidgets(label, (tester) async {
      _useSurface(tester);
      await tester.pumpWidget(
        _wrap(
          PlacementsApi(FakeApi(), investments: specInvestments()),
          today: today,
        ),
      );
      await tester.pumpAndSettle();
      final (:hover, mouse: _) = await _chartHover(tester);

      // The chart ends today: no point after it.
      expect(find.byKey(Key('placementSlot-${lastIndex + 1}')), findsNothing);
      final last = await hover(lastIndex);
      expect(last, contains(lastDate));
      expect(last, contains('Valeur ${_money(3184000)}'));
      expect(last, contains('Versements nets ${_money(2700000)}'));
    });
  }

  testWidgets('entering a value submits it for the selected placement', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = PlacementsApi(FakeApi(), investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementEnterValue')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('valuationValue')), '32000');
    await tester.enterText(find.byKey(const Key('valuationNote')), 'Relevé');
    await tester.tap(find.byKey(const Key('valuationSubmit')));
    await tester.pumpAndSettle();

    final (id, valuation) = controller.valuations.single;
    expect(id, 'i1');
    expect(valuation['value_minor'], 3200000);
    expect(valuation['note'], 'Relevé');
    // Dated today unless the user says otherwise.
    expect(valuation['valued_on'], '2026-06-15');
    expect(find.byKey(const Key('valuationModal')), findsNothing);
  });

  testWidgets('a value dated after today is refused', (tester) async {
    _useSurface(tester);
    final controller = PlacementsApi(FakeApi(), investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementEnterValue')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('valuationValue')), '32000');
    await tester.enterText(
      find.byKey(const Key('valuationDate')),
      '16/06/2026',
    );
    await tester.tap(find.byKey(const Key('valuationSubmit')));
    await tester.pumpAndSettle();

    expect(
      find.text('Saisissez une date passée ou celle du jour.'),
      findsOneWidget,
    );
    expect(controller.valuations, isEmpty);
  });

  testWidgets('a withdrawal is entered as a negative amount', (tester) async {
    _useSurface(tester);
    final controller = PlacementsApi(FakeApi(), investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementAddMovement')));
    await tester.pumpAndSettle();
    expect(find.text('Un montant négatif est un retrait.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('movementAmount')), '-250');
    await tester.tap(find.byKey(const Key('movementSubmit')));
    await tester.pumpAndSettle();

    expect(controller.movements.single.$2['amount_minor'], -25000);
  });

  testWidgets('« Nouveau placement » creates with its opening history', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = PlacementsApi(FakeApi(), investments: _longList());
    await tester.pumpWidget(_wrapWithActions(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('addPlacementButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('placementFormName')), 'PER');
    await tester.enterText(
      find.byKey(const Key('placementFormInstitution')),
      'Courtier Nord',
    );
    await tester.enterText(
      find.byKey(const Key('placementFormOpenedOn')),
      '02/01/2024',
    );
    await tester.enterText(
      find.byKey(const Key('placementFormPayments')),
      '1000',
    );
    await tester.tap(find.byKey(const Key('placementFormEnvelope')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PER').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('placementFormSubmit')));
    await tester.pumpAndSettle();

    expect(controller.created.single, {
      'name': 'PER',
      'institution': 'Courtier Nord',
      'envelope': 'per',
      'opened_on': '2024-01-02',
      'initial_payments_minor': 100000,
    });
    // The new one is selected and in sight, past a list that scrolls.
    expect(
      find.byKey(const Key('placementRow-new')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('closing asks the date and the final amount', (tester) async {
    _useSurface(tester);
    final controller = PlacementsApi(FakeApi(), investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('placementMenu-close')));
    await tester.pumpAndSettle();
    expect(find.text('Clôturer ce placement ?'), findsOneWidget);
    expect(
      find.text(
        'Il quitte la synthèse à la date de clôture et reste dans la liste, '
        'grisé. Son historique est conservé.',
      ),
      findsOneWidget,
    );
    // The date and the amount side by side, aligned by their input.
    expect(
      tester.getTopLeft(find.byKey(const Key('closePlacementDate'))).dy,
      tester.getTopLeft(find.byKey(const Key('closePlacementAmount'))).dy,
    );
    await tester.enterText(
      find.byKey(const Key('closePlacementAmount')),
      '31840',
    );
    await tester.tap(find.byKey(const Key('closePlacementSubmit')));
    await tester.pumpAndSettle();

    expect(controller.closes.single.$2['final_amount_minor'], 3184000);
  });

  testWidgets('a failed load says so and retries', (tester) async {
    _useSurface(tester);
    await tester.pumpWidget(_wrap(PlacementsApi(FakeApi(), failLoad: true)));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Les placements n’ont pas pu être chargés. Rien n’a été modifié.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('placementsRetryButton')), findsOneWidget);
  });

  testWidgets('renders in English with no leftover French', (tester) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(
        PlacementsApi(FakeApi(), investments: specInvestments()),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Declared value'), findsWidgets);
    expect(find.text('Net payments'), findsWidgets);
    expect(find.text('Unrealised gain'), findsOneWidget);
    expect(find.text('of net payments'), findsOneWidget);
    expect(find.text('Enter a value'), findsOneWidget);
    expect(find.text('Movements'), findsOneWidget);
    expect(find.textContaining('Versement'), findsNothing);
    expect(find.textContaining('Valeur'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
