import 'package:bastide/app/text_scale_provider.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/categories/presentation/categories_top_bar_actions.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/categories_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/rules_fixtures.dart';
import '../../support/rules_api.dart';
import '../../support/pump_panel.dart';

/// The panel with its title-bar controls above it, as the shell lays it out.
RulesApi _backend(List<Rule> rules, {int applyCount = 0, bool fails = false}) =>
    RulesApi(
      FakeApi(),
      rules: rules,
      applyCount: applyCount,
      failRules: fails,
      categories: [
        testCategory(id: 'food', name: 'category.food'),
        testCategory(
          id: 'groceries',
          parentId: 'food',
          name: 'category.food.groceries',
        ),
      ],
    );

Widget _wrap({
  required RulesApi rules,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  double? textScale,
}) {
  return panelApp(
    const Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: CategoriesTopBarActions(),
          ),
          Expanded(child: CategoriesScreen()),
        ],
      ),
    ),
    api: rules.api,
    locale: locale,
    theme: theme,
    overrides: [
      if (textScale != null) textScaleProvider.overrideWithValue(textScale),
    ],
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

const _builtinPack = {
  'id': 'fr-starter',
  'name': 'Commerçants français',
  'locale': 'fr',
  'rule_count': 12,
  'imported': false,
};

/// Each of [finders] starts after the previous one ends.
void _expectLeftToRight(WidgetTester tester, List<Finder> finders) {
  for (var i = 1; i < finders.length; i++) {
    expect(
      tester.getRect(finders[i]).left,
      greaterThanOrEqualTo(tester.getRect(finders[i - 1]).right),
      reason: '${finders[i]} follows ${finders[i - 1]}',
    );
  }
}

void main() {
  testWidgets('a row opens the rule editor', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(rules: _backend([testRule()])));
    await tester.pumpAndSettle();

    await tester.tap(find.text('CARREFOUR'));
    await tester.pumpAndSettle();

    expect(find.text('Modifier la règle'), findsOneWidget);
  });

  testWidgets('dragging a row by its grip reorders through the controller', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final rules = _backend([
      testRule(),
      testRule(id: 'r2', priority: 2, pattern: 'SNCF'),
      testRule(id: 'r3', priority: 3, pattern: 'FNAC'),
    ]);
    await tester.pumpWidget(_wrap(rules: rules));
    await tester.pumpAndSettle();

    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('ruleHandle-r1'))),
    );
    await tester.pump(kLongPressTimeout);
    await drag.moveBy(const Offset(0, AppSizes.tableRow * 2.5));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();

    // Only the rules whose place changed are renumbered: r1 leaves the top.
    final moved = {
      for (final (id, body) in rules.withIds('PATCH', '/rules/:id'))
        id: body['priority'],
    };
    expect(moved['r1'], isNot(1));
    expect(moved.keys, isNot(contains('r3')));
  });

  testWidgets('after a deletion, a new rule is proposed last, not inside '
      'the order', (tester) async {
    _useDesktopSurface(tester);
    final rules = _backend([
      testRule(),
      testRule(id: 'r2', priority: 2, pattern: 'SNCF'),
      testRule(id: 'r3', priority: 3, pattern: 'FNAC'),
    ]);
    rules.api.reply('POST', '/rules/preview', {
      'match_count': 0,
      'samples': <dynamic>[],
    });
    await tester.pumpWidget(_wrap(rules: rules));
    await tester.pumpAndSettle();

    await tester.tap(find.text('CARREFOUR'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ruleFormDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ruleDeleteConfirmButton')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('addRuleButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ruleFormPattern')), 'MARKET');
    await tester.tap(find.byKey(const Key('ruleFormCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alimentation › Courses').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ruleFormSubmit')));
    await tester.pumpAndSettle();

    // Two rules are left, priorities 2 and 3: the count would propose 3.
    expect(rules.bodiesOf('POST', '/rules').single['priority'], 4);
  });

  testWidgets('« Exécuter les règles » shows the count and the reassurance', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final rules = _backend([testRule()], applyCount: 48);
    await tester.pumpWidget(_wrap(rules: rules));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('applyRulesButton')));
    await tester.pumpAndSettle();

    expect(rules.api.callsTo('POST', '/rules/apply'), hasLength(1));
    expect(find.byKey(const Key('appToast')), findsOneWidget);
    expect(find.text('48 opérations recatégorisées'), findsOneWidget);
    expect(
      find.text('Vos catégories choisies à la main n’ont pas été modifiées.'),
      findsOneWidget,
    );
  });

  testWidgets('the pack buttons follow « Règles », before the filter and the '
      'note', (tester) async {
    _useDesktopSurface(tester);
    final rules = _backend([testRule()]);
    rules.api.reply('GET', '/rules/packs/builtin', [_builtinPack]);
    await tester.pumpWidget(_wrap(rules: rules));
    await tester.pumpAndSettle();

    final header = [
      find.descendant(
        of: find.byKey(const Key('rulesPane')),
        matching: find.text('Règles'),
      ),
      find.byKey(const Key('rulePackImportButton')),
      find.byKey(const Key('rulePackImportBuiltinButton')),
      find.byKey(const Key('rulePackExportButton')),
      find.byKey(const Key('rulesPriorityNote')),
    ];
    _expectLeftToRight(tester, header);

    await tester.tap(find.byKey(const Key('categoryTreeItem-food')));
    await tester.pumpAndSettle();
    _expectLeftToRight(
      tester,
      header..insert(4, find.byKey(const Key('rulesFilterChip'))),
    );
  });

  for (final locale in const [Locale('fr'), Locale('en')]) {
    for (final scale in const [AppTextScale.large, AppTextScale.xlarge]) {
      testWidgets('the rules header fits the smallest window in '
          '${locale.languageCode} at text × $scale', (tester) async {
        // The panel gets what the expanded sidebar leaves it.
        tester.view.physicalSize = Size(
          AppSizes.windowMin.width - AppSizes.sidebar,
          AppSizes.windowMin.height,
        );
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final rules = RulesApi(
          FakeApi(),
          rules: [testRule(categoryId: 'own')],
          categories: [
            testCategory(
              id: 'own',
              userId: 'u1',
              name: 'Travaux de la maison de campagne et du grand jardin',
              isSystem: false,
            ),
          ],
        );
        rules.api.reply('GET', '/rules/packs/builtin', [_builtinPack]);
        await tester.pumpWidget(
          _wrap(rules: rules, locale: locale, textScale: scale),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('categoryTreeItem-own')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rulesFilterChip')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a load failure renders the error state with a retry', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(rules: _backend(const [], fails: true)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rulesErrorText')), findsOneWidget);
    expect(find.byKey(const Key('rulesRetryButton')), findsOneWidget);
  });
}
