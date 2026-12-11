import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/rules/application/rule_preview_controller.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:bastide/features/rules/presentation/rule_editor_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/categories_fixtures.dart';
import '../../support/rules_api.dart';
import '../../support/rules_fixtures.dart';
import '../../support/pump_panel.dart';

Map<String, dynamic> _previewJson({int count = 7, bool withSample = true}) => {
  'match_count': count,
  'samples': withSample
      ? [
          {
            'id': 't1',
            'description_clean': 'CB CARREFOUR PARIS 15',
            'booked_date': '2026-05-14',
          },
        ]
      : <dynamic>[],
};

Widget _wrap(FakeApi api, {Rule? initial}) {
  RulesApi(
    api,
    categories: [
      testCategory(id: 'food', name: 'category.food'),
      testCategory(
        id: 'groceries',
        parentId: 'food',
        name: 'category.food.groceries',
      ),
    ],
  );
  return panelApp(
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showRuleEditor(context, initial: initial),
          child: const Text('open'),
        ),
      ),
      floatingActionButton: Builder(
        builder: (context) => TextButton(
          onPressed: () => showRuleEditor(context),
          child: const Text('new'),
        ),
      ),
    ),
    api: api,
  );
}

Future<void> _openEditor(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Advances past the debounce and lets the response land.
///
/// `pumpAndSettle` alone will not do it: it only advances the clock while
/// frames are scheduled, and a resting form schedules none — so the debounce
/// timer would sit unfired and every preview assertion would pass for the
/// wrong reason.
Future<void> _settlePreview(WidgetTester tester) async {
  await tester.pump(rulePreviewDebounce + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

void main() {
  late FakeApi api;

  setUp(() => api = FakeApi());

  testWidgets(
    'the preview is debounced: one request for a burst of keystrokes',
    (tester) async {
      api.reply('POST', '/rules/preview', _previewJson());

      await tester.pumpWidget(_wrap(api));
      await _openEditor(tester);

      for (final text in ['C', 'CA', 'CAR', 'CARR', 'CARREFOUR']) {
        await tester.enterText(find.byKey(const Key('ruleFormPattern')), text);
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(api.callsTo('POST', '/rules/preview'), isEmpty);

      await _settlePreview(tester);
      final body = api.callsTo('POST', '/rules/preview').single.json;
      expect(body['pattern'], 'CARREFOUR');
    },
  );

  testWidgets(
    'an uncompilable regex renders on the pattern field, not as zero matches',
    (tester) async {
      api.on(
        'POST',
        '/rules/preview',
        (_) => throw const ApiFailure(
          code: 'RULE_PATTERN_INVALID',
          message: 'unbalanced parenthesis',
        ),
      );

      await tester.pumpWidget(_wrap(api));
      await _openEditor(tester);
      await tester.enterText(
        find.byKey(const Key('ruleFormPattern')),
        '(CARREFOUR',
      );
      await _settlePreview(tester);

      expect(
        find.text("Ce motif n’est pas une expression régulière valide."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('rulePreviewBanner')), findsNothing);
      expect(find.textContaining('aucune transaction'), findsNothing);
    },
  );

  testWidgets('saving creates the rule with the typed condition', (
    tester,
  ) async {
    api.reply('POST', '/rules/preview', _previewJson());

    await tester.pumpWidget(_wrap(api));
    await _openEditor(tester);

    await tester.enterText(
      find.byKey(const Key('ruleFormPattern')),
      'CARREFOUR',
    );
    await _settlePreview(tester);

    await tester.tap(find.byKey(const Key('ruleFormCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alimentation › Courses').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ruleFormSubmit')));
    await tester.pumpAndSettle();

    final body = api.callsTo('POST', '/rules').single.json;
    expect(body['pattern'], 'CARREFOUR');
    expect(body['category_id'], 'groceries');
    expect(body['match_type'], 'contains');
    expect(find.byKey(const Key('ruleFormSubmit')), findsNothing);
  });

  testWidgets(
    'a new rule opened after editing another shows no match note until a pattern is typed',
    (tester) async {
      api.reply('POST', '/rules/preview', _previewJson(withSample: false));

      await tester.pumpWidget(
        _wrap(api, initial: testRule(pattern: 'EXEMPLE')),
      );
      await _openEditor(tester);
      await _settlePreview(tester);
      expect(
        find.text('Correspond à 7 opérations existantes.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('ruleFormCancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('new'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rulePreviewBanner')), findsNothing);
      expect(api.callsTo('POST', '/rules/preview'), hasLength(1));
    },
  );

  testWidgets('editing a rule with a start date previews only from that date', (
    tester,
  ) async {
    api.reply('POST', '/rules/preview', _previewJson());

    await tester.pumpWidget(
      _wrap(
        api,
        initial: testRule(
          pattern: 'CARTE X4821',
          appliesFrom: DateTime(2026, 3, 1),
        ),
      ),
    );
    await _openEditor(tester);
    await _settlePreview(tester);

    final body = api.callsTo('POST', '/rules/preview').single.json;
    expect(body['applies_from'], '2026-03-01');
  });
}
