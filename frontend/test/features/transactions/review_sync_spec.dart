import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/transactions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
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

const _books = TransactionCategory(
  id: 'c-books',
  name: 'category.shopping.books',
  kind: 'expense',
  icon: 'book',
  color: 'cat0',
);

Transaction _proposed(int index) => Transaction(
  id: 't-$index',
  accountId: 'a1',
  bookedDate: DateTime(2026, 3, 10 + index),
  valueDate: null,
  amountMinor: -1000 * index,
  currency: 'EUR',
  descriptionRaw: 'CB LIBRAIRIE EXEMPLE $index',
  descriptionClean: 'Librairie Exemple',
  memo: null,
  merchant: 'Librairie Exemple',
  category: _books,
  categorizationSource: CategorizationSource.model,
  categorizationConfidence: 0.8,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-$index',
  createdAt: DateTime.utc(2026, 3, 10),
  updatedAt: DateTime.utc(2026, 3, 10),
);

/// The backend's side of the queue: a patch files the row, and the next read
/// of the queue no longer lists it.
FakeApi _api() {
  final api = FakeApi();
  TransactionsApi(api, items: [for (var i = 1; i <= 4; i++) _proposed(i)]);
  AccountsApi(api, accounts: [_account]);
  serveSettings(api, aiEnabled: true);
  return api;
}

class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}

void main() {
  testWidgets(
    'confirming two of four moves the badge, the progress and the queue together',
    (tester) async {
      tester.view.physicalSize = const Size(1216, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(_api()),
            transactionFiltersProvider.overrideWith(_ReviewFilters.new),
          ],
          child: MaterialApp(
            locale: const Locale('fr'),
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: TransactionsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('À vérifier 4', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('0 sur 4 classées'), findsOneWidget);

      for (final id in ['t-2', 't-4']) {
        await tester.tap(
          find.descendant(
            of: find.byKey(Key('reviewRow-$id')),
            matching: find.byKey(const Key('reviewRowConfirmButton')),
          ),
        );
        await tester.pumpAndSettle();
      }

      expect(
        find.textContaining('À vérifier 2', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('2 sur 4 classées'), findsOneWidget);
      for (final id in ['t-2', 't-4']) {
        expect(find.byKey(Key('reviewRow-$id')), findsNothing);
      }
      for (final id in ['t-1', 't-3']) {
        expect(find.byKey(Key('reviewRow-$id')), findsOneWidget);
      }
    },
  );
}
