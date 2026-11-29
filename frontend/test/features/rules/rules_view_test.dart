import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/features/categories/application/categories_controller.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/categories/presentation/categories_top_bar_actions.dart';
import 'package:bastide/features/rules/application/rule_match_counts.dart';
import 'package:bastide/features/rules/application/rules_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_categories_controller.dart';
import '../../support/fake_rules_controller.dart';

/// The panel with its title-bar controls above it, as the shell lays it out.
Widget _wrap({
  required FakeRulesController rules,
  FakeCategoriesController? categories,
  Map<String, int> matchCounts = const {},
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      rulesControllerProvider.overrideWith(() => rules),
      categoriesControllerProvider.overrideWith(
        () =>
            categories ??
            FakeCategoriesController(
              initialCategories: [
                testCategory(id: 'food', name: 'category.food'),
                testCategory(
                  id: 'groceries',
                  parentId: 'food',
                  name: 'category.food.groceries',
                ),
              ],
            ),
      ),
      ruleMatchCountsProvider.overrideWith((ref) async => matchCounts),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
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
    ),
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a row opens the rule editor', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(rules: FakeRulesController(initialRules: [testRule()])),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('CARREFOUR'));
    await tester.pumpAndSettle();

    expect(find.text('Modifier la règle'), findsOneWidget);
  });

  testWidgets('dragging a row by its grip reorders through the controller', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final rules = FakeRulesController(
      initialRules: [
        testRule(),
        testRule(id: 'r2', priority: 2, pattern: 'SNCF'),
        testRule(id: 'r3', priority: 3, pattern: 'FNAC'),
      ],
    );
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

    expect(rules.reorderCalls, hasLength(1));
    expect(rules.reorderCalls.single.oldIndex, 0);
  });

  testWidgets('toggling a rule calls the controller', (tester) async {
    _useDesktopSurface(tester);
    final rules = FakeRulesController(initialRules: [testRule()]);
    await tester.pumpWidget(_wrap(rules: rules));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ruleToggle-r1')));
    await tester.pumpAndSettle();

    expect(rules.toggleCalls, [(id: 'r1', enabled: false)]);
  });

  testWidgets('« Exécuter les règles » shows the count and the reassurance', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final rules = FakeRulesController(
      initialRules: [testRule()],
      applyCount: 48,
    );
    await tester.pumpWidget(_wrap(rules: rules));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('applyRulesButton')));
    await tester.pumpAndSettle();

    expect(rules.applyCalls, 1);
    expect(find.byKey(const Key('appToast')), findsOneWidget);
    expect(find.text('48 opérations recatégorisées'), findsOneWidget);
    expect(
      find.text('Vos catégories choisies à la main n’ont pas été modifiées.'),
      findsOneWidget,
    );
  });

  testWidgets('with no rule at all, the pane explains what a rule does', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(rules: FakeRulesController()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rulesEmptyState')), findsOneWidget);
    expect(find.text('Aucune règle'), findsOneWidget);
    expect(find.byKey(const Key('emptyStateAddRuleButton')), findsOneWidget);
  });

  testWidgets('a load failure renders the error state with a retry', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(rules: FakeRulesController(loadError: Exception('boom'))),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rulesErrorText')), findsOneWidget);
    expect(find.byKey(const Key('rulesRetryButton')), findsOneWidget);
  });
}
