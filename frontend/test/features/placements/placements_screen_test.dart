import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_table.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/features/placements/domain/investment.dart';
import 'package:bastide/features/placements/presentation/placements_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/placements_fixtures.dart';

String _money(int minor, {String locale = 'fr', bool signed = false}) =>
    formatAmount(
      amountMinor: minor,
      currency: 'EUR',
      locale: locale,
      showPositiveSign: signed,
    );

Widget _wrap(
  FakePlacementsController controller, {
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  Map<String, InvestmentDetail> details = const {},
}) => ProviderScope(
  overrides: placementsOverrides(controller, details: details),
  child: MaterialApp(
    locale: locale,
    theme: theme ?? AppTheme.dark,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: const Scaffold(body: PlacementsScreen()),
  ),
);

/// [_wrap] with the top bar's actions, where « Nouveau placement » lives.
Widget _wrapWithActions(FakePlacementsController controller) => ProviderScope(
  overrides: placementsOverrides(controller),
  child: MaterialApp(
    locale: const Locale('fr'),
    theme: AppTheme.dark,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: const Scaffold(
      body: Column(
        children: [
          PlacementsTopBarActions(),
          Expanded(child: PlacementsScreen()),
        ],
      ),
    ),
  ),
);

/// The 1440 × 900 frame less the sidebar: 224 px expanded, 56 collapsed.
void _useSurface(WidgetTester tester, {double width = 1216}) {
  tester.view.physicalSize = Size(width, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Finder _inInspector(Finder finder) => find.descendant(
  of: find.byKey(const Key('placementInspector')),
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

void main() {
  testWidgets('the summary line, the table and the first one selected', (
    tester,
  ) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(FakePlacementsController(investments: specInvestments())),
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
    expect(find.text('+16,1 % des versements'), findsOneWidget);

    for (final header in [
      'Placement',
      'Versements nets',
      'Valeur déclarée',
      'Plus-value',
      'Valeur au',
    ]) {
      expect(find.text(header), findsWidgets);
    }
    expect(
      _text(tester, 'placementSubtitle-i1'),
      'PEA · Courtier Nord · ouvert en mars 2023',
    );
    expect(_text(tester, 'placementValue-i1'), _money(3184000));
    expect(
      _text(tester, 'placementGain-i1'),
      '${_money(484000, signed: true)} +17,9 %',
    );

    final first = tester.widget<AppTableRow>(
      find.byKey(const Key('placementRow-i1')),
    );
    expect(first.selected, isTrue);
    expect(first.twoLines, isTrue);
    expect(_inInspector(find.text('PEA')), findsOneWidget);
    expect(
      _inInspector(find.text('Courtier Nord · ouvert le 14\u00A0mars 2023')),
      findsOneWidget,
    );
    expect(_inInspector(find.text('au 30\u00A0avr. 2026')), findsOneWidget);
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
    expect(_inInspector(find.text('Valeur saisie')), findsNWidgets(2));
    expect(_inInspector(find.text(_money(50000, signed: true))), findsOne);
    expect(_inInspector(find.text('Versement · Ouverture')), findsOneWidget);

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

  testWidgets('a stale value: the warning date and its banner', (tester) async {
    _useSurface(tester);
    final controller = FakePlacementsController(investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('placementStaleBanner-i3')), findsOneWidget);
    expect(
      find.text('PEE Entreprise : la valeur date de plus de quatre mois.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('placementStaleBanner-i1')), findsNothing);

    await tester.tap(find.byKey(const Key('placementStaleAction-i3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('valuationModal')), findsOneWidget);
    expect(
      find.text('Recopiez la valeur totale indiquée sur votre relevé.'),
      findsOneWidget,
    );
  });

  testWidgets('a closed placement is dimmed and offers « Rouvrir »', (
    tester,
  ) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(
        FakePlacementsController(
          investments: [testInvestment(closedOn: DateTime(2026, 2, 1))],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<AppTableRow>(find.byKey(const Key('placementRow-i1')))
          .dimmed,
      isTrue,
    );
    expect(find.text('Saisir la valeur'), findsNothing);

    await tester.tap(find.byKey(const Key('placementMenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('placementMenu-reopen')), findsOneWidget);
    expect(find.byKey(const Key('placementMenu-close')), findsNothing);
  });

  testWidgets('entering a value submits it for the selected placement', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = FakePlacementsController(investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementEnterValue')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('valuationValue')), '32000');
    await tester.enterText(find.byKey(const Key('valuationNote')), 'Relevé');
    await tester.tap(find.byKey(const Key('valuationSubmit')));
    await tester.pumpAndSettle();

    final (id, _, value, note) = controller.valuationCalls.single;
    expect(id, 'i1');
    expect(value, 3200000);
    expect(note, 'Relevé');
    expect(find.byKey(const Key('valuationModal')), findsNothing);
  });

  testWidgets('a withdrawal is entered as a negative amount', (tester) async {
    _useSurface(tester);
    final controller = FakePlacementsController(investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementAddMovement')));
    await tester.pumpAndSettle();
    expect(find.text('Un montant négatif est un retrait.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('movementAmount')), '-250');
    await tester.tap(find.byKey(const Key('movementSubmit')));
    await tester.pumpAndSettle();

    expect(controller.movementCalls.single.$3, -25000);
  });

  testWidgets('« Nouveau placement » creates with its opening history', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = FakePlacementsController(investments: specInvestments());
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

    expect(controller.createCalls.single, {
      'name': 'PER',
      'institution': 'Courtier Nord',
      'envelope': Envelope.per,
      'opened_on': DateTime(2024, 1, 2),
      'payments': 100000,
      'value': null,
    });
  });

  testWidgets('closing asks the date and the final amount', (tester) async {
    _useSurface(tester);
    final controller = FakePlacementsController(investments: specInvestments());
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

    expect(controller.closeCalls.single.$3, 3184000);
  });

  testWidgets('deleting says the history goes and asks first', (tester) async {
    _useSurface(tester);
    final controller = FakePlacementsController(investments: specInvestments());
    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placementMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('placementMenu-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer le placement « PEA » ?'), findsOneWidget);
    expect(
      find.text(
        'Ses valeurs saisies et ses versements seront supprimés. Vos comptes '
        'ne sont pas modifiés.',
      ),
      findsOneWidget,
    );
    expect(controller.deleteCalls, isEmpty);
    await tester.tap(find.byKey(const Key('deletePlacementSubmit')));
    await tester.pumpAndSettle();

    expect(controller.deleteCalls, ['i1']);
  });

  testWidgets('a failed load says so and retries', (tester) async {
    _useSurface(tester);
    await tester.pumpWidget(
      _wrap(FakePlacementsController(loadError: ApiFailure.unknown())),
    );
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
        FakePlacementsController(investments: specInvestments()),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Declared value'), findsWidgets);
    expect(find.text('Net payments'), findsWidgets);
    expect(find.text('Unrealised gain'), findsOneWidget);
    expect(find.text('Enter a value'), findsOneWidget);
    expect(find.text('Movements'), findsOneWidget);
    expect(find.textContaining('Versement'), findsNothing);
    expect(find.textContaining('Valeur'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
