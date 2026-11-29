import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/application/accounts_controller.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/categorization/application/run_controller.dart';
import 'package:bastide/features/categorization/domain/categorization_run.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/data/transactions_repository.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/transactions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/fake_accounts_controller.dart';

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

/// The sidecar's side of the queue, in memory: a patch files the row, and
/// the next read of the queue no longer lists it.
class _QueueRepository extends Mock implements TransactionsRepository {
  _QueueRepository(List<Transaction> rows)
    : _rows = {for (final r in rows) r.id: r};

  final Map<String, Transaction> _rows;

  @override
  Future<TransactionsPage> list({
    String? accountId,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? categoryId,
    bool? needsReview,
    String? importBatchId,
    String? q,
    int page = 1,
    bool includeLinkedCards = false,
  }) async {
    final items = [
      for (final row in _rows.values)
        if (needsReview != true || row.needsReview) row,
    ];
    return TransactionsPage(
      items: items,
      page: page,
      pageSize: 50,
      total: items.length,
    );
  }

  @override
  Future<Transaction> update(
    String id, {
    String? categoryId,
    String? descriptionClean,
    String? merchant,
  }) async {
    final filed = _rows[id]!.copyWith(
      categorizationSource: CategorizationSource.user,
      needsReview: false,
    );
    _rows[id] = filed;
    return filed;
  }
}

class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}

void main() {
  testWidgets('after Confirmer the badge, the progress and the queue agree', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1216, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          transactionsRepositoryProvider.overrideWithValue(
            _QueueRepository([for (var i = 1; i <= 4; i++) _proposed(i)]),
          ),
          transactionFiltersProvider.overrideWith(_ReviewFilters.new),
          transactionCategoriesProvider.overrideWith(
            (ref) async => const <AppCategory>[],
          ),
          accountsControllerProvider.overrideWith(
            () => FakeAccountsController(initialAccounts: [_account]),
          ),
          aiAvailabilityProvider.overrideWith(
            (ref) async => const AiAvailability(enabled: true, reachable: true),
          ),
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

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('reviewRow-t-2')),
        matching: find.byKey(const Key('reviewRowConfirmButton')),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('À vérifier 3', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('1 sur 4 classées'), findsOneWidget);
    expect(find.byKey(const Key('reviewRow-t-2')), findsNothing);
    for (final id in ['t-1', 't-3', 't-4']) {
      expect(find.byKey(Key('reviewRow-$id')), findsOneWidget);
    }
  });
}
