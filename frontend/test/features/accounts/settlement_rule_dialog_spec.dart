import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/settlement_rule_dialog.dart';
import 'package:bastide/features/rules/application/rule_preview_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';

final _card = Account(
  id: 'card',
  name: 'Carte ••4821',
  type: AccountType.deferredCard,
  institution: 'Crédit Agricole',
  currency: 'EUR',
  settlementAccountId: 'checking',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// The card's rule endpoints and the rule preview, faked at the API edge.
FakeApi _api({
  Map<String, dynamic>? rule,
  String? suggestedPattern,
  String? suggestedAppliesFrom,
  bool saveFails = false,
}) {
  final api = FakeApi()
    ..reply('GET', '/accounts/card/settlement-rule', {
      'rule': rule,
      'suggested_pattern': suggestedPattern,
      'suggested_applies_from': suggestedAppliesFrom,
    })
    ..reply('POST', '/rules/preview', {
      'match_count': 9,
      'samples': [
        {
          'id': 't1',
          'description_clean': 'DEPENSES CARTE X4821 AU 29/09/26',
          'booked_date': '2026-09-30',
        },
      ],
    })
    ..reply('PUT', '/accounts/card/settlement-rule', {
      'recategorized_count': 9,
    });
  if (saveFails) api.fail('PUT', '/accounts/card/settlement-rule');
  return api;
}

Widget _wrap(FakeApi api, {bool proposed = false}) => ProviderScope(
  overrides: [apiClientProvider.overrideWithValue(api)],
  child: MaterialApp(
    locale: const Locale('fr'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showSettlementRuleDialog(context, _card, proposed: proposed),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  // The preview waits for the typing to pause.
  await tester.pump(rulePreviewDebounce);
  await tester.pumpAndSettle();
}

String _from(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('settlementRuleFromField')),
        matching: find.byType(TextField),
      ),
    )
    .controller!
    .text;

void main() {
  testWidgets('proposes the suggested pattern and saves it', (tester) async {
    final api = _api(
      suggestedPattern: 'DEPENSES CARTE X4821',
      suggestedAppliesFrom: '2026-01-30',
    );
    await tester.pumpWidget(_wrap(api));
    await _open(tester);

    final field = tester.widget<TextField>(
      find.byKey(const Key('settlementRulePatternField')),
    );
    expect(field.controller!.text, 'DEPENSES CARTE X4821');
    expect(_from(tester), '30/01/2026');
    // The preview counts what the rule will file: from its start date only.
    expect(api.lastBody('POST', '/rules/preview'), {
      'match_field': 'description_clean',
      'match_type': 'contains',
      'pattern': 'DEPENSES CARTE X4821',
      'applies_from': '2026-01-30',
    });
    expect(find.byKey(const Key('rulePreviewBanner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('settlementRuleSaveButton')));
    await tester.pumpAndSettle();

    expect(api.lastBody('PUT', '/accounts/card/settlement-rule'), {
      'match_type': 'contains',
      'pattern': 'DEPENSES CARTE X4821',
      'applies_from': '2026-01-30',
    });
    expect(
      find.text('Règle enregistrée : 9 prélèvements classés en virement.'),
      findsOneWidget,
    );
  });

  testWidgets('an empty pattern is refused, and later saves nothing', (
    tester,
  ) async {
    final api = _api();
    await tester.pumpWidget(_wrap(api));
    await _open(tester);

    await tester.tap(find.byKey(const Key('settlementRuleSaveButton')));
    await tester.pumpAndSettle();
    expect(
      find.text('Indiquez le texte qui désigne le prélèvement.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('settlementRuleSecondaryButton')));
    await tester.pumpAndSettle();
    expect(api.callsTo('PUT', '/accounts/card/settlement-rule'), isEmpty);
    expect(find.byType(SettlementRuleDialog), findsNothing);
  });

  testWidgets('a failed save stays open with the error, input kept', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(_api(suggestedPattern: 'PRLV CARTE X4821', saveFails: true)),
    );
    await _open(tester);

    await tester.tap(find.byKey(const Key('settlementRuleSaveButton')));
    await tester.pumpAndSettle();

    expect(find.byType(SettlementRuleDialog), findsOneWidget);
    expect(find.byKey(const Key('appModalSaveError')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('settlementRulePatternField')),
          )
          .controller!
          .text,
      'PRLV CARTE X4821',
    );
  });
}
