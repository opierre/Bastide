import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/categories_fixtures.dart';
import '../../support/rules_fixtures.dart';
import '../../support/rules_api.dart';
import '../../support/keyboard.dart';
import '../../support/pump_panel.dart';

Widget _wrap({
  required RulesApi backend,
  List<Rule> rules = const [],
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) {
  backend.rules.addAll([for (final rule in rules) ruleJson(rule)]);
  return panelApp(
    const Scaffold(body: CategoriesScreen()),
    api: backend.api,
    locale: locale,
    theme: theme,
  );
}

RulesApi _backend(List<AppCategory> categories, {bool fails = false}) =>
    RulesApi(FakeApi(), categories: categories, failCategories: fails);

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
          backend: _backend([
            _food,
            _groceries,
            testCategory(id: 'transport', name: 'category.transport'),
          ]),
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

  testWidgets('Tab reaches a category and Enter selects it', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        backend: _backend([_food, _groceries]),
        rules: [testRule(id: 'r1', categoryId: 'groceries')],
      ),
    );
    await tester.pumpAndSettle();

    await tabTo(tester, find.byKey(const Key('categoryTreeItem-food')));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rulesFilterChip')), findsOneWidget);
    expect(
      find.byKey(const Key('categoryTreeSubitem-groceries')),
      findsOneWidget,
    );
  });

  // --- system versus custom ----------------------------------------------------------

  testWidgets(
    'deleting a custom category asks first, then takes its rules with it',
    (tester) async {
      _useDesktopSurface(tester);
      final backend = _backend([_own, _food]);
      await tester.pumpWidget(
        _wrap(
          backend: backend,
          rules: [
            testRule(id: 'r1', pattern: 'CAFE DU PORT', categoryId: 'own'),
            testRule(id: 'r2', priority: 2, categoryId: 'food'),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ruleRow-r1')), findsOneWidget);

      await _hover(tester, find.byKey(const Key('categoryTreeItem-own')));
      await tester.tap(find.byKey(const Key('categoryMenu-own')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryDelete-own')));
      await tester.pumpAndSettle();
      expect(backend.ids('DELETE', '/categories/:id'), isEmpty);
      expect(
        find.textContaining('Ses sous-catégories et ses règles'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('categoryDeleteConfirmButton')));
      await tester.pumpAndSettle();
      expect(backend.ids('DELETE', '/categories/:id'), ['own']);
      expect(find.byKey(const Key('categoryTreeItem-own')), findsNothing);
      expect(find.byKey(const Key('ruleRow-r1')), findsNothing);
      expect(find.byKey(const Key('ruleRow-r2')), findsOneWidget);
    },
  );

  testWidgets(
    'deleting a category can move its transactions and rules to another one',
    (tester) async {
      _useDesktopSurface(tester);
      final backend = _backend([
        _own,
        testCategory(
          id: 'cinema',
          userId: 'u1',
          parentId: 'own',
          name: 'Cinéma',
          isSystem: false,
        ),
        _food,
      ]);
      await tester.pumpWidget(
        _wrap(
          backend: backend,
          rules: [
            testRule(id: 'r1', pattern: 'CINE LUMIERE', categoryId: 'cinema'),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await _hover(tester, find.byKey(const Key('categoryTreeItem-own')));
      await tester.tap(find.byKey(const Key('categoryMenu-own')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryDelete-own')));
      await tester.pumpAndSettle();
      expect(find.text('Aucune (à vérifier)'), findsOneWidget);

      // The rule row behind the modal names the subcategory already.
      final cinema = find.text('Épargne projet › Cinéma');
      final behind = cinema.evaluate().length;
      final food = find.text('Alimentation').evaluate().length;
      await tester.tap(find.byKey(const Key('categoryDeleteReplacement')));
      await tester.pumpAndSettle();
      // The category and its subcategories are being deleted: not offered.
      expect(cinema.evaluate().length, behind);
      expect(find.text('Alimentation').evaluate().length, food + 1);
      await tester.tap(find.text('Alimentation').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('passeront dans « Alimentation »'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('categoryDeleteConfirmButton')));
      await tester.pumpAndSettle();
      final call = backend.api.callsTo('DELETE', '/categories/:id').single;
      expect(call.params['id'], 'own');
      expect(call.query, {'replacement_id': 'food'});
      expect(find.byKey(const Key('categoryTreeItem-own')), findsNothing);
      expect(find.byKey(const Key('ruleRow-r1')), findsOneWidget);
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
      _wrap(backend: _backend([_own]), locale: const Locale('en')),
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
    final backend = _backend([_food]);
    await tester.pumpWidget(_wrap(backend: backend));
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

    expect(backend.bodiesOf('POST', '/categories'), [
      {
        'name': 'Projets',
        'kind': 'income',
        'icon': 'star',
        'color': 'cat3',
        'parent_id': null,
      },
    ]);
    expect(find.byKey(const Key('categoryFormModal')), findsNothing);
  });

  testWidgets('a refused save shows the frame’s banner and keeps the input', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final backend = _backend([_food])..api.fail('POST', '/categories');
    await tester.pumpWidget(_wrap(backend: backend));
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

  // --- non-happy paths, themes and locales ---------------------------------------------

  testWidgets('a load failure renders the error state with a retry', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(backend: _backend(const [], fails: true)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('categoriesErrorText')), findsOneWidget);
    expect(find.byKey(const Key('categoriesRetryButton')), findsOneWidget);
  });
}
