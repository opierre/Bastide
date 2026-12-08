import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/rules/application/rule_preview_controller.dart';
import 'package:bastide/features/rules/presentation/always_categorize_modal.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/transactions_api.dart';
import '../../support/pump_panel.dart';

final _transaction = Transaction(
  id: 't1',
  accountId: 'a1',
  bookedDate: DateTime(2026, 5, 11),
  valueDate: null,
  amountMinor: -18744,
  currency: 'EUR',
  descriptionRaw: 'PRLV SEPA ASSUR MAIF',
  descriptionClean: 'Assur Maif',
  memo: null,
  merchant: 'MAIF',
  category: null,
  categorizationSource: CategorizationSource.uncategorized,
  categorizationConfidence: null,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-1',
  createdAt: DateTime.utc(2026, 5, 11),
  updatedAt: DateTime.utc(2026, 5, 11),
);

/// « Logement » and its « Assurance habitation » child, so the select renders
/// the disambiguating parent path the rules editor uses.
List<Map<String, dynamic>> _categoryCatalog() => [
  {
    'id': 'c-housing',
    'user_id': null,
    'parent_id': null,
    'name': 'category.housing',
    'kind': 'expense',
    'icon': 'home',
    'color': 'cat1',
    'is_system': true,
  },
  {
    'id': 'c-home-insurance',
    'user_id': null,
    'parent_id': 'c-housing',
    'name': 'category.housing.home_insurance',
    'kind': 'expense',
    'icon': 'home',
    'color': 'cat1',
    'is_system': true,
  },
];

Map<String, dynamic> _ruleJson() => {
  'id': 'r9',
  'priority': 4,
  'match_field': 'description_clean',
  'match_type': 'contains',
  'pattern': 'ASSUR MAIF',
  'category_id': 'c-home-insurance',
  'enabled': true,
  'created_at': '2026-05-11T00:00:00Z',
};

void main() {
  late FakeApi api;

  setUp(() {
    api = FakeApi();
    api.reply('GET', '/transactions', transactionsPageJson([_transaction]));

    api.reply('GET', '/rules', <dynamic>[]);
    api.reply('GET', '/categories', _categoryCatalog());
    api.reply('GET', '/rules/suggestion', {
      'match_field': 'description_clean',
      'match_type': 'contains',
      'pattern': 'ASSUR MAIF',
    });
    api.reply('POST', '/rules/preview', {
      'match_count': 7,
      'samples': <dynamic>[],
    });
    api.reply('POST', '/rules/from-transaction', {
      'rule': _ruleJson(),
      'recategorized_count': 7,
    });
  });

  Widget wrap({Locale locale = const Locale('fr')}) => panelApp(
    Scaffold(body: AlwaysCategorizeModal(transactionId: _transaction.id)),
    api: api,
    locale: locale,
  );

  /// The modal is 520 px on the 1440×900 desktop frame the design targets;
  /// the default 800×600 test surface makes its body scroll, which puts the
  /// footer controls out of reach of a tap.
  void useDesktopSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// The preview is debounced, so the banner only appears once the pause has
  /// elapsed — the same wait the rules editor needs.
  Future<void> settlePreview(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(rulePreviewDebounce);
    await tester.pumpAndSettle();
  }

  testWidgets('pre-fills the form from the server suggestion', (tester) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(wrap());
    await settlePreview(tester);

    expect(
      find.text('Une règle classe ces opérations à chaque import, sans IA.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('alwaysRulePattern')))
          .controller
          ?.text,
      'ASSUR MAIF',
    );
    expect(api.callsTo('GET', '/rules/suggestion').single.query, {
      'transaction_id': 't1',
    });
  });

  testWidgets('creating posts the expected payload and reports the count', (
    tester,
  ) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(wrap());
    await settlePreview(tester);

    await tester.tap(find.byKey(const Key('alwaysRuleCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logement › Assurance habitation').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('alwaysRuleSubmit')));
    await tester.pumpAndSettle();

    expect(api.lastBody('POST', '/rules/from-transaction'), {
      'transaction_id': 't1',
      'match_field': 'description_clean',
      'match_type': 'contains',
      'pattern': 'ASSUR MAIF',
      'category_id': 'c-home-insurance',
      // Checked by default, per frame ⑧.
      'apply_now': true,
    });
  });

  testWidgets('a category is required before the rule can be created', (
    tester,
  ) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(wrap());
    await settlePreview(tester);

    await tester.tap(find.byKey(const Key('alwaysRuleSubmit')));
    await tester.pumpAndSettle();

    // A field error under « Catégorie cible », not a banner.
    expect(
      find.text('Choisissez la catégorie que cette règle attribue.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('appModalSaveError')), findsNothing);
    expect(api.callsTo('POST', '/rules/from-transaction'), isEmpty);
  });

  testWidgets('a failed save shows the frame banner and keeps the input', (
    tester,
  ) async {
    api.on(
      'POST',
      '/rules/from-transaction',
      (_) => throw const ApiFailure(code: 'NETWORK_ERROR', message: 'down'),
    );

    useDesktopSurface(tester);
    await tester.pumpWidget(wrap());
    await settlePreview(tester);

    await tester.tap(find.byKey(const Key('alwaysRuleCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logement › Assurance habitation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('alwaysRuleSubmit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('appModalSaveError')), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('alwaysRulePattern')))
          .controller
          ?.text,
      'ASSUR MAIF',
    );
  });
}
