import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/transactions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/categories_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/rules_api.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';

// Every name, amount and date below is invented.

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'Banque Exemple',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

final _food = testCategory(id: 'food', name: 'category.food');
final _own = testCategory(
  id: 'own',
  userId: 'u1',
  name: 'Épargne projet',
  icon: 'star',
  color: 'cat0',
  isSystem: false,
);

Transaction _transaction({TransactionCategory? category}) => Transaction(
  id: 't1',
  accountId: 'a1',
  bookedDate: DateTime(2026, 5, 11),
  valueDate: null,
  amountMinor: -4_250,
  currency: 'EUR',
  descriptionRaw: 'CB BOUTIQUE EXEMPLE',
  descriptionClean: 'Boutique Exemple',
  memo: null,
  merchant: 'Boutique Exemple',
  category: category,
  categorizationSource: CategorizationSource.user,
  categorizationConfidence: null,
  needsReview: false,
  fitid: null,
  dedupHash: 'hash-t1',
  createdAt: DateTime.utc(2026, 5, 11),
  updatedAt: DateTime.utc(2026, 5, 11),
);

/// One backend behind both panels: the ledger, and a category catalog that
/// creating and renaming change.
RulesApi _backend(Transaction transaction) {
  final api = FakeApi();
  TransactionsApi(api, items: [transaction]);
  AccountsApi(api, accounts: [_account]);
  serveSettings(api);
  // Registered last so its stateful `/categories` routes win.
  return RulesApi(api, categories: [_food, _own]);
}

/// One app session over [backend]: the panel on display changes through the
/// returned notifier while the providers live on, as with the app shell's
/// navigation.
Future<ValueNotifier<Widget>> _session(
  WidgetTester tester,
  RulesApi backend,
) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final panel = ValueNotifier<Widget>(const TransactionsScreen());
  addTearDown(panel.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(backend.api)],
      child: MaterialApp(
        locale: const Locale('fr'),
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ValueListenableBuilder<Widget>(
            valueListenable: panel,
            builder: (context, value, _) => value,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return panel;
}

Future<void> _show(
  WidgetTester tester,
  ValueNotifier<Widget> panel,
  Widget to,
) async {
  panel.value = to;
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a category created in Catégories is offered by the transaction picker',
    (tester) async {
      final backend = _backend(_transaction());
      final panel = await _session(tester, backend);

      await _show(tester, panel, const CategoriesScreen());
      await tester.tap(find.byKey(const Key('addCategoryButton')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('categoryFormName')),
        'Vacances',
      );
      await tester.tap(find.byKey(const Key('categoryFormSubmit')));
      await tester.pumpAndSettle();

      await _show(tester, panel, const TransactionsScreen());
      await tester.tap(find.byKey(const Key('transactionRowCategory')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('categoryPickerItem-new-3')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('categoryPickerList')),
          matching: find.text('Vacances'),
        ),
        findsOneWidget,
      );
      expect(backend.api.callsTo('GET', '/categories'), hasLength(1));
    },
  );

  testWidgets(
    'a category renamed in Catégories shows its new name in the transactions',
    (tester) async {
      final backend = _backend(
        _transaction(
          category: const TransactionCategory(
            id: 'own',
            name: 'Épargne projet',
            kind: 'expense',
            icon: 'star',
            color: 'cat0',
          ),
        ),
      );
      final panel = await _session(tester, backend);
      expect(find.text('Épargne projet'), findsOneWidget);

      await _show(tester, panel, const CategoriesScreen());
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(
        tester.getCenter(find.byKey(const Key('categoryTreeItem-own'))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryMenu-own')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryEdit-own')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('categoryFormName')),
        'Projets maison',
      );
      await tester.tap(find.byKey(const Key('categoryFormSubmit')));
      await tester.pumpAndSettle();

      await _show(tester, panel, const TransactionsScreen());

      expect(find.text('Projets maison'), findsOneWidget);
      expect(find.text('Épargne projet'), findsNothing);
    },
  );
}
