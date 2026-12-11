import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/categorization/domain/categorization_run.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/review_queue.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';
import '../../support/pump_panel.dart';

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'BNP Paribas',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

const _electronics = TransactionCategory(
  id: 'c-electronics',
  name: 'category.shopping.electronics',
  kind: 'expense',
  icon: 'devices',
  color: 'cat0',
);

const _catalog = [
  AppCategory(
    id: 'c-electronics',
    userId: null,
    parentId: null,
    name: 'category.shopping.electronics',
    kind: 'expense',
    icon: 'devices',
    color: 'cat0',
    isSystem: true,
  ),
];

/// The frame ⑥ demo row: « CB NOVATECH SAS 12/05 », proposed « Électronique »
/// at 71 %, still `needs_review`.
Transaction _proposed({String id = 't-proposed', double confidence = 0.71}) =>
    Transaction(
      id: id,
      accountId: 'a1',
      bookedDate: DateTime(2026, 5, 12),
      valueDate: null,
      amountMinor: -4990,
      currency: 'EUR',
      descriptionRaw: 'CB NOVATECH SAS 12/05',
      descriptionClean: 'Novatech',
      memo: null,
      merchant: 'Novatech',
      category: _electronics,
      categorizationSource: CategorizationSource.model,
      categorizationConfidence: confidence,
      needsReview: true,
      fitid: null,
      dedupHash: 'hash-proposed',
      createdAt: DateTime.utc(2026, 5, 12),
      updatedAt: DateTime.utc(2026, 5, 12),
    );

/// « VIR RECU M. DUBOIS » — the model had nothing for it.
Transaction _unproposed({String id = 't-none'}) => Transaction(
  id: id,
  accountId: 'a1',
  bookedDate: DateTime(2026, 5, 9),
  valueDate: null,
  amountMinor: 42000,
  currency: 'EUR',
  descriptionRaw: 'VIR RECU M. DUBOIS',
  descriptionClean: 'Virement Dubois',
  memo: null,
  merchant: null,
  category: null,
  categorizationSource: CategorizationSource.uncategorized,
  categorizationConfidence: null,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-none',
  createdAt: DateTime.utc(2026, 5, 9),
  updatedAt: DateTime.utc(2026, 5, 9),
);

class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}

Widget _wrap({
  required TransactionsApi backend,
  required AiAvailability availability,
  Locale locale = const Locale('fr'),
}) {
  AccountsApi(backend.api, accounts: [_account]);
  serveSettings(
    backend.api,
    aiEnabled: availability.enabled,
    reachable: availability.reachable,
  );
  return panelApp(
    const Scaffold(body: ReviewQueue()),
    api: backend.api,
    locale: locale,
    overrides: [transactionFiltersProvider.overrideWith(_ReviewFilters.new)],
  );
}

TransactionsApi _backend(List<Transaction> items) =>
    TransactionsApi(FakeApi(), items: items, categories: _catalog);

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

const _aiOn = AiAvailability(enabled: true, reachable: true);

void main() {
  testWidgets('a proposed row shows the category label and its confidence', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final items = [_proposed()];
    final backend = _backend(items);
    await tester.pumpWidget(_wrap(backend: backend, availability: _aiOn));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('reviewRowProposal')), findsOneWidget);
    expect(find.text('Électronique'), findsOneWidget);
    // A percentage set as text, never the raw 0.71 nor a gauge.
    expect(find.text('confiance 71 %'), findsOneWidget);
    expect(find.textContaining('0.71'), findsNothing);
    expect(find.byKey(const Key('reviewRowConfirmButton')), findsOneWidget);
    expect(find.byKey(const Key('reviewRowCorrectButton')), findsOneWidget);
    expect(find.byKey(const Key('reviewRowAlwaysButton')), findsOneWidget);
    expect(find.text('CB NOVATECH SAS 12/05'), findsOneWidget);
  });

  testWidgets('Confirmer assigns the proposed category', (tester) async {
    _useDesktopSurface(tester);
    final items = [_proposed()];
    final backend = _backend(items);
    await tester.pumpWidget(_wrap(backend: backend, availability: _aiOn));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reviewRowConfirmButton')));
    await tester.pumpAndSettle();

    expect(backend.patched.single.$1, 't-proposed');
    expect(backend.patched.single.$2, {'category_id': 'c-electronics'});
  });

  testWidgets(
    'a Confirmer that fails keeps the row, ready again, and says why',
    (tester) async {
      _useDesktopSurface(tester);
      final backend = _backend([_proposed()]);
      backend.api.fail(
        'PATCH',
        '/transactions/:id',
        code: 'TRANSACTION_NOT_FOUND',
      );
      await tester.pumpWidget(_wrap(backend: backend, availability: _aiOn));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('reviewRowConfirmButton')));
      await tester.pumpAndSettle();

      expect(find.text('Transaction introuvable.'), findsOneWidget);
      expect(find.byKey(const Key('reviewRow-t-proposed')), findsOneWidget);
      expect(find.text('0 sur 1 classées'), findsOneWidget);
      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('reviewRowConfirmButton')))
            .isLoading,
        isFalse,
      );
    },
  );

  testWidgets(
    'with AI off rows say « Aucune proposition » and one Note invites',
    (tester) async {
      _useDesktopSurface(tester);
      final items = [_proposed(), _unproposed()];
      final backend = _backend(items);
      await tester.pumpWidget(
        _wrap(backend: backend, availability: AiAvailability.unavailable),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reviewRowProposal')), findsNothing);
      expect(find.byKey(const Key('reviewRowConfirmButton')), findsNothing);
      expect(find.byKey(const Key('reviewRowNoProposal')), findsNWidgets(2));
      expect(
        find.byKey(const Key('reviewRowChooseCategory')),
        findsNWidgets(2),
      );
      expect(find.byKey(const Key('reviewAiNote')), findsNothing);
      expect(find.byKey(const Key('reviewQueueRunButton')), findsNothing);
      expect(
        find.text(
          'Activez l’IA locale pour classer les opérations que vos règles '
          'n’ont pas reconnues.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('reviewAiInvitationLink')), findsOneWidget);
    },
  );

  testWidgets(
    'confirming the 50 rows shown brings the 51st up, not the empty state',
    (tester) async {
      _useDesktopSurface(tester);
      final backend = _backend([
        for (var i = 1; i <= 51; i++) _proposed(id: 't-$i'),
      ]);
      await tester.pumpWidget(_wrap(backend: backend, availability: _aiOn));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reviewRow-t-51')), findsNothing);

      for (var i = 1; i <= 50; i++) {
        await tester.tap(find.byKey(const Key('reviewRowConfirmButton')).first);
        await tester.pumpAndSettle();
      }

      expect(find.byKey(const Key('reviewRow-t-51')), findsOneWidget);
      expect(find.byKey(const Key('reviewQueueEmpty')), findsNothing);
      expect(find.text('50 sur 51 classées'), findsOneWidget);
    },
  );

  testWidgets('confirming the last row of the queue shows the empty state', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(backend: _backend([_proposed()]), availability: _aiOn),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reviewRowConfirmButton')));
    await tester.pumpAndSettle();

    expect(find.text('Rien à vérifier'), findsOneWidget);
    expect(find.text('1 sur 1 classées'), findsOneWidget);
  });

  testWidgets('an empty queue says so, with no button', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(backend: _backend(const []), availability: _aiOn),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rien à vérifier'), findsOneWidget);
    expect(
      find.text('Toutes vos opérations ont une catégorie.'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('reviewQueueEmpty')),
        matching: find.byType(AppButton),
      ),
      findsNothing,
    );
  });

  testWidgets('renders under en with no leftover French', (tester) async {
    _useDesktopSurface(tester);
    final items = [_proposed(), _unproposed()];
    final backend = _backend(items);
    await tester.pumpWidget(
      _wrap(backend: backend, availability: _aiOn, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Statement label'), findsOneWidget);
    expect(find.text('Proposal'), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
    expect(find.text('Correct'), findsOneWidget);
    expect(find.text('No proposal'), findsOneWidget);
    expect(find.text('0 of 2 filed'), findsOneWidget);
    expect(find.textContaining('confidence 71'), findsOneWidget);
    expect(find.textContaining('confiance'), findsNothing);
  });
}
