import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/categories/application/categories_controller.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/rules/application/rule_match_counts.dart';
import 'package:bastide/features/rules/application/rules_controller.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_categories_controller.dart';
import '../../support/fake_rules_controller.dart';

Widget _wrap({
  required FakeCategoriesController controller,
  List<Rule> rules = const [],
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      categoriesControllerProvider.overrideWith(() => controller),
      rulesControllerProvider.overrideWith(
        () => FakeRulesController(initialRules: rules),
      ),
      ruleMatchCountsProvider.overrideWith((ref) async => const {}),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: CategoriesScreen()),
    ),
  );
}

/// The panel is drawn for the 1440×900 desktop frame the design targets.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _hover(WidgetTester tester, Finder finder) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(gesture.removePointer);
  await gesture.addPointer(location: Offset.zero);
  await gesture.moveTo(tester.getCenter(finder));
  await tester.pumpAndSettle();
}

final _food = testCategory(id: 'food', name: 'category.food');
final _groceries = testCategory(
  id: 'groceries',
  parentId: 'food',
  name: 'category.food.groceries',
);
final _own = testCategory(
  id: 'own',
  userId: 'u1',
  name: 'Épargne projet',
  icon: 'star',
  color: 'cat0',
  isSystem: false,
);

void main() {
  // --- counts -----------------------------------------------------------------------

  // --- selection and expansion -------------------------------------------------------

  testWidgets(
    'selecting a category filters the rules, opens it, and the x returns to all',
    (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(
          controller: FakeCategoriesController(
            initialCategories: [
              _food,
              _groceries,
              testCategory(id: 'transport', name: 'category.transport'),
            ],
          ),
          rules: [
            testRule(id: 'r1', categoryId: 'groceries'),
            testRule(
              id: 'r2',
              priority: 2,
              pattern: 'SNCF',
              categoryId: 'transport',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('categoryTreeSubitem-groceries')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('categoryTreeItem-food')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('categoryTreeSubitem-groceries')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('addSubcategory-food')), findsOneWidget);
      expect(find.byKey(const Key('rulesFilterChip')), findsOneWidget);
      expect(find.byKey(const Key('ruleRow-r1')), findsOneWidget);
      expect(find.byKey(const Key('ruleRow-r2')), findsNothing);
      // Filtered: no drag, the grip is hidden, the position stays.
      expect(find.byKey(const Key('ruleHandle-r1')), findsNothing);
      expect(find.byKey(const Key('rulePosition-r1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('rulesFilterClear')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rulesFilterChip')), findsNothing);
      expect(find.byKey(const Key('ruleRow-r2')), findsOneWidget);
      expect(find.byKey(const Key('ruleHandle-r1')), findsOneWidget);
    },
  );

  // --- system versus custom ----------------------------------------------------------

  testWidgets('a system category shows the lock on hover and offers no menu', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(controller: FakeCategoriesController(initialCategories: [_food])),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('categoryLock-food')), findsNothing);

    await _hover(tester, find.byKey(const Key('categoryTreeItem-food')));

    expect(find.byKey(const Key('categoryLock-food')), findsOneWidget);
    expect(find.byKey(const Key('categoryMenu-food')), findsNothing);
  });

  testWidgets(
    'deleting a custom category asks first, then calls the controller',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = FakeCategoriesController(initialCategories: [_own]);
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await _hover(tester, find.byKey(const Key('categoryTreeItem-own')));
      await tester.tap(find.byKey(const Key('categoryMenu-own')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryDelete-own')));
      await tester.pumpAndSettle();
      expect(controller.deleteCalls, isEmpty);

      await tester.tap(find.byKey(const Key('categoryDeleteConfirmButton')));
      await tester.pumpAndSettle();
      expect(controller.deleteCalls, ['own']);
    },
  );

  // --- the category form ---------------------------------------------------------------

  Future<void> openOwnDelete(WidgetTester tester) async {
    await _hover(tester, find.byKey(const Key('categoryTreeItem-own')));
    await tester.tap(find.byKey(const Key('categoryMenu-own')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('categoryDelete-own')));
    await tester.pumpAndSettle();
  }

  testWidgets('the delete confirmation in English', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        controller: FakeCategoriesController(initialCategories: [_own]),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await openOwnDelete(tester);

    expect(find.text('Delete the category “Épargne projet”?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('creating saves the name, kind, icon and colour chosen', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = FakeCategoriesController(initialCategories: [_food]);
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addCategoryButton')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('categoryFormName')),
      'Projets',
    );
    await tester.tap(find.byKey(const Key('categoryFormKind-income')));
    await tester.tap(find.byKey(const Key('categoryFormIcon-star')));
    await tester.tap(find.byKey(const Key('categoryFormColor-cat3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('categoryFormSubmit')));
    await tester.pumpAndSettle();

    expect(controller.createCalls, [
      {
        'name': 'Projets',
        'kind': 'income',
        'icon': 'star',
        'color': 'cat3',
        'parentId': null,
      },
    ]);
    expect(find.byKey(const Key('categoryFormModal')), findsNothing);
  });

  testWidgets('a refused save shows the frame’s banner and keeps the input', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = FakeCategoriesController(initialCategories: [_food])
      ..errorOnCreate = Exception('refused');
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addCategoryButton')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('categoryFormName')),
      'Projets',
    );
    await tester.tap(find.byKey(const Key('categoryFormSubmit')));
    await tester.pumpAndSettle();

    expect(
      find.text('Une erreur est survenue. Veuillez réessayer.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('categoryFormModal')), findsOneWidget);
    expect(find.text('Projets'), findsOneWidget);
  });

  testWidgets(
    'a subcategory is saved under its parent, with its parent’s hue',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = FakeCategoriesController(initialCategories: [_food]);
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryTreeToggle-food')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('addSubcategory-food')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('categoryFormName')),
        'Marché',
      );
      await tester.tap(find.byKey(const Key('categoryFormSubmit')));
      await tester.pumpAndSettle();

      final call = controller.createCalls.single;
      expect(call['parentId'], 'food');
      expect(call['kind'], 'expense');
      expect(call['color'], 'cat2');
    },
  );

  // --- non-happy paths, themes and locales ---------------------------------------------

  testWidgets('a load failure renders the error state with a retry', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(controller: FakeCategoriesController(loadError: Exception('boom'))),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('categoriesErrorText')), findsOneWidget);
    expect(find.byKey(const Key('categoriesRetryButton')), findsOneWidget);
  });
}
