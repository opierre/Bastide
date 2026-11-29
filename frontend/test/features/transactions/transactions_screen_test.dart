import 'dart:io';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_table.dart';
import 'package:bastide/features/accounts/application/accounts_controller.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/categorization/application/run_controller.dart';
import 'package:bastide/features/categorization/domain/categorization_run.dart';
import 'package:bastide/features/rules/application/rule_preview_controller.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:bastide/features/transactions/application/review_count_provider.dart';
import 'package:bastide/features/transactions/application/transaction_selection.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/data/transactions_repository.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/review_queue.dart';
import 'package:bastide/features/transactions/presentation/transactions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/fake_accounts_controller.dart';
import '../../support/fake_transactions_controller.dart';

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

const _insurance = TransactionCategory(
  id: 'c-insurance',
  name: 'Assurance habitation',
  kind: 'expense',
  icon: 'home',
  color: 'cat1',
);

const _catalog = [
  AppCategory(
    id: 'c-home',
    userId: null,
    parentId: null,
    name: 'category.housing',
    kind: 'expense',
    icon: 'home',
    color: 'cat1',
    isSystem: true,
  ),
  AppCategory(
    id: 'c-insurance',
    userId: 'u1',
    parentId: 'c-home',
    name: 'Assurance habitation',
    kind: 'expense',
    icon: 'home',
    color: 'cat1',
    isSystem: false,
  ),
];

Transaction _transaction({
  String id = 't1',
  DateTime? bookedDate,
  int amountMinor = -18_744,
  String? merchant = 'Mutuelle Exemple',
  String descriptionRaw = 'PRLV SEPA ASSUR EXEMPLE',
  TransactionCategory? category = _insurance,
  CategorizationSource source = CategorizationSource.rule,
  double? confidence,
  bool needsReview = false,
}) => Transaction(
  id: id,
  accountId: 'a1',
  bookedDate: bookedDate ?? DateTime(2026, 5, 11),
  valueDate: null,
  amountMinor: amountMinor,
  currency: 'EUR',
  descriptionRaw: descriptionRaw,
  descriptionClean: descriptionRaw,
  memo: null,
  merchant: merchant,
  category: category,
  categorizationSource: source,
  categorizationConfidence: confidence,
  needsReview: needsReview,
  fitid: null,
  dedupHash: 'hash-$id',
  createdAt: DateTime.utc(2026, 5, 11),
  updatedAt: DateTime.utc(2026, 5, 11),
);

TransactionsPage _page(List<Transaction> items, {int? net, int? total}) =>
    TransactionsPage(
      items: items,
      page: 1,
      pageSize: 50,
      total: total ?? items.length,
      netMinor: net,
    );

final _details = TransactionContext(
  importBatchId: 'b1',
  importFileName: 'releve-mai.ofx',
  rule: const TransactionRuleRef(id: 'r1', pattern: 'ASSUR EXEMPLE'),
  series: TransactionSeriesRef(
    id: 's1',
    cadence: 'yearly',
    nextExpectedDate: DateTime(2026, 11, 21),
  ),
  sameMerchant: [
    SameMerchantOperation(
      id: 't-old',
      bookedDate: DateTime(2025, 11, 21),
      amountMinor: -17_990,
      currency: 'EUR',
    ),
  ],
);

Widget _wrap({
  required FakeTransactionsController controller,
  int reviewCount = 0,
  TransactionContext? details,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  String? operationId,
  TransactionFilters? filters,
  bool withSearch = false,
}) {
  return ProviderScope(
    overrides: [
      transactionsControllerProvider.overrideWith(() => controller),
      transactionsRepositoryProvider.overrideWithValue(_Repository()),
      if (filters != null)
        transactionFiltersProvider.overrideWith(() => _PresetFilters(filters)),
      transactionCategoriesProvider.overrideWith((ref) async => _catalog),
      accountsControllerProvider.overrideWith(
        () => FakeAccountsController(initialAccounts: [_account]),
      ),
      reviewCountProvider.overrideWith((ref) async => reviewCount),
      transactionContextProvider.overrideWith(
        (ref, id) async => details ?? _details,
      ),
      aiAvailabilityProvider.overrideWith(
        (ref) async => AiAvailability.unavailable,
      ),
      ruleSuggestionProvider.overrideWith(
        (ref, transactionId) async => const RuleSuggestion(
          matchField: RuleMatchField.descriptionClean,
          matchType: RuleMatchType.contains,
          pattern: 'ASSUR',
        ),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: withSearch
            ? Column(
                children: [
                  const TransactionsTopBarActions(),
                  Expanded(child: TransactionsScreen(operationId: operationId)),
                ],
              )
            : TransactionsScreen(operationId: operationId),
      ),
    ),
  );
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(TransactionsScreen)));

/// The 1440 × 900 frame the design targets, less the 224 px sidebar.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1216, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(
  WidgetTester tester, {
  List<Transaction>? items,
  int? net,
  int reviewCount = 0,
  TransactionContext? details,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  FakeTransactionsController? controller,
  String? operationId,
  TransactionFilters? filters,
  bool withSearch = false,
}) async {
  _useDesktopSurface(tester);
  await tester.pumpWidget(
    _wrap(
      controller:
          controller ??
          FakeTransactionsController(
            initialPage: _page(items ?? [_transaction()], net: net),
          ),
      reviewCount: reviewCount,
      details: details,
      locale: locale,
      theme: theme,
      operationId: operationId,
      filters: filters,
      withSearch: withSearch,
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps the row's name, clear of the category label (which opens the picker).
Future<void> _select(WidgetTester tester, String id) async {
  await tester.tapAt(
    tester.getTopLeft(find.byKey(Key('transactionRow-$id'))) +
        const Offset(AppSpacing.pageX + AppSpacing.xl, AppSizes.tableRow / 2),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('tabs', () {
    testWidgets('« À vérifier » opens the review queue', (tester) async {
      await _pump(tester, reviewCount: 1);

      await tester.tap(find.byKey(const Key('appTab-1')));
      await tester.pumpAndSettle();

      expect(
        _container(tester).read(transactionFiltersProvider).isReviewTab,
        true,
      );
      expect(find.byType(ReviewQueue), findsOneWidget);
      expect(find.byKey(const Key('transactionsListPane')), findsNothing);
    });
  });

  group('list pane', () {
    testWidgets('groups rows by day, newest first', (tester) async {
      await _pump(
        tester,
        items: [
          _transaction(id: 't1', bookedDate: DateTime(2026, 5, 14)),
          _transaction(id: 't2', bookedDate: DateTime(2026, 5, 14)),
          _transaction(id: 't3', bookedDate: DateTime(2026, 5, 9)),
        ],
      );

      final groups = tester
          .widgetList<AppTableGroupRow>(find.byType(AppTableGroupRow))
          .map((row) => row.label)
          .toList();
      expect(groups, ['14\u00A0mai 2026', '9\u00A0mai 2026']);
      expect(
        tester.getTopLeft(find.byKey(const Key('transactionRow-t2'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('transactionRow-t3'))).dy,
        ),
      );
    });

    testWidgets('the filter row ends on the count and the signed net', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [
          _transaction(id: 't1'),
          _transaction(id: 't2', amountMinor: 250_000),
        ],
        net: 231_256,
      );

      expect(find.text('2 opérations · net '), findsOneWidget);
      final net = tester.widget<AmountText>(
        find.byKey(const Key('transactionsNet')),
      );
      expect(net.amountMinor, 231_256);
      expect(net.showPositiveSign, isTrue);
      expect(find.text('+2 312,56 €'), findsOneWidget);
    });

    testWidgets('« Tous les comptes » lifts a picked account', (tester) async {
      await _pump(tester);
      final select = find.byKey(const Key('transactionsAccountFilter'));

      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compte courant').last);
      await tester.pumpAndSettle();
      expect(
        _container(tester).read(transactionFiltersProvider).accountId,
        'a1',
      );

      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tous les comptes').last);
      await tester.pumpAndSettle();
      expect(
        _container(tester).read(transactionFiltersProvider).accountId,
        isNull,
      );
    });

    testWidgets('the import filter names its file and lifts on « x »', (
      tester,
    ) async {
      await _pump(tester);
      _container(tester)
          .read(transactionFiltersProvider.notifier)
          .showImport(
            const ImportBatchFilter(id: 'b1', fileName: 'releve-mai.ofx'),
            accountId: 'a1',
          );
      await tester.pumpAndSettle();

      expect(find.text('Import : releve-mai.ofx'), findsOneWidget);
      await tester.tap(find.byKey(const Key('transactionsImportFilterRemove')));
      await tester.pumpAndSettle();

      final filters = _container(tester).read(transactionFiltersProvider);
      expect(filters.importBatch, isNull);
      expect(filters.accountId, 'a1');
    });

    testWidgets('tapping the category opens the picker, which applies', (
      tester,
    ) async {
      final controller = FakeTransactionsController(
        initialPage: _page([_transaction(category: null)]),
      );
      await _pump(tester, controller: controller);

      await tester.tap(find.byKey(const Key('transactionRowCategory')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('categoryPickerSearchField')),
        findsOneWidget,
      );
      expect(find.text('Changer de catégorie'), findsOneWidget);
      // The shared picker search field, at the Text field size (#330).
      expect(
        tester
            .getSize(find.byKey(const Key('categoryPickerSearchField')))
            .height,
        AppSizes.formField,
      );
      // Categories and their subcategories, each a category label.
      expect(
        find.byKey(const Key('categoryPickerItem-c-insurance')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('categoryPickerItem-c-insurance')));
      await tester.pumpAndSettle();

      expect(controller.updateCategoryCalls, [
        (transactionId: 't1', categoryId: 'c-insurance'),
      ]);
      expect(find.byKey(const Key('categoryPickerSearchField')), findsNothing);
    });
  });

  group('selection and keyboard', () {
    testWidgets('↑ ↓ move the selection and C opens the picker', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [
          _transaction(id: 't1'),
          _transaction(id: 't2'),
          _transaction(id: 't3'),
        ],
      );
      await _select(tester, 't1');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_container(tester).read(selectedTransactionProvider), 't2');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(_container(tester).read(selectedTransactionProvider), 't1');

      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('categoryPickerSearchField')),
        findsOneWidget,
      );
    });
  });

  group('inspector', () {
    testWidgets('a charge in no series offers « Marquer comme récurrent »', (
      tester,
    ) async {
      await _pump(
        tester,
        details: const TransactionContext(
          importBatchId: 'b1',
          importFileName: 'releve-mai.ofx',
          rule: null,
          series: null,
          sameMerchant: [],
        ),
      );
      await _select(tester, 't1');

      expect(
        find.byKey(const Key('transactionInspectorMarkRecurring')),
        findsOneWidget,
      );
      expect(find.text('Aucune opération antérieure.'), findsOneWidget);
      // No rule filed it: the action creates one.
      expect(
        find.byKey(const Key('transactionInspectorCreateRule')),
        findsOneWidget,
      );
      expect(find.text('Créer une règle'), findsOneWidget);
    });

    testWidgets('« Même marchand » lists earlier operations', (tester) async {
      await _pump(tester);
      await _select(tester, 't1');

      expect(find.text('Même marchand'), findsOneWidget);
      final row = find.byKey(
        const Key('transactionInspectorSameMerchant-t-old'),
      );
      expect(
        find.descendant(of: row, matching: find.text('21\u00A0nov. 2025')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('−179,90 €')),
        findsOneWidget,
      );
    });

    testWidgets('a rule-filed row offers « Modifier la règle »', (
      tester,
    ) async {
      await _pump(tester);
      await _select(tester, 't1');

      expect(find.text('Modifier la règle'), findsOneWidget);
      expect(
        find.byKey(const Key('transactionInspectorCreateRule')),
        findsNothing,
      );
    });
  });

  group('deep link', () {
    testWidgets('selects the operation and opens the inspector', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [
          _transaction(),
          _transaction(id: 't2', merchant: 'Cafe du Port'),
        ],
        operationId: 't2',
      );

      expect(_container(tester).read(selectedTransactionProvider), 't2');
      expect(find.byKey(const Key('transactionInspector')), findsOneWidget);
    });
  });

  group('search field', () {
    Finder field() => find.descendant(
      of: find.byKey(const Key('transactionsSearchField')),
      matching: find.byType(TextField),
    );
    String text(WidgetTester tester) =>
        tester.widget<TextField>(field()).controller!.text;

    testWidgets('typing filters the list', (tester) async {
      await _pump(tester, withSearch: true);
      await tester.enterText(field(), 'loyer');
      await tester.pump();

      expect(_container(tester).read(transactionFiltersProvider).q, 'loyer');
      expect(text(tester), 'loyer');
    });

    testWidgets('« Effacer les filtres » clears it', (tester) async {
      await _pump(tester, withSearch: true);
      await tester.enterText(field(), 'loyer');
      await tester.pump();

      _container(
        tester,
      ).read(transactionFiltersProvider.notifier).clearFilters();
      await tester.pumpAndSettle();

      expect(text(tester), isEmpty);
    });
  });

  group('states', () {
    testWidgets('no transaction at all: the empty state, no tabs', (
      tester,
    ) async {
      await _pump(tester, items: []);

      expect(find.text('Aucune transaction'), findsOneWidget);
      expect(
        find.text('Importez un relevé pour voir vos opérations ici.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('transactionsGoToImportsButton')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('transactionsTabs')), findsNothing);
    });

    testWidgets('renders in English', (tester) async {
      await _pump(tester, locale: const Locale('en'), reviewCount: 3);
      await _select(tester, 't1');

      expect(find.text('All'), findsOneWidget);
      expect(
        find.textContaining('To review 3', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Operation'), findsOneWidget);
      expect(find.text('Filed by'), findsOneWidget);
      expect(find.text('Same merchant'), findsOneWidget);
      expect(find.text('rule “ASSUR EXEMPLE”'), findsOneWidget);
      expect(find.textContaining('opération'), findsNothing);
    });
  });
}

/// Filters already set when the panel opens.
class _PresetFilters extends TransactionFiltersNotifier {
  _PresetFilters(this.initial);

  final TransactionFilters initial;

  @override
  TransactionFilters build() => initial;
}

/// The repository a deep link reads its operation from: `t2` exists, any
/// other id is unknown, and `offline` fails as an unreachable sidecar would.
class _Repository extends Mock implements TransactionsRepository {
  @override
  Future<Transaction> get(String id) async => switch (id) {
    't2' => _transaction(id: 't2'),
    'offline' => throw const SocketException('Connection refused'),
    _ => throw const ApiFailure(
      code: 'TRANSACTION_NOT_FOUND',
      message: 'Transaction not found',
    ),
  };
}
