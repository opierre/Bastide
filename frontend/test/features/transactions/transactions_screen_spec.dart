import 'package:bastide/core/changes/data_change.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_table.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/transactions/application/transaction_selection.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/date_range_modal.dart';
import 'package:bastide/features/transactions/presentation/review_queue.dart';
import 'package:bastide/features/transactions/presentation/transactions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';
import '../../support/pump_panel.dart';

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
  required TransactionsApi backend,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  String? operationId,
  TransactionFilters? filters,
  bool withSearch = false,
}) {
  AccountsApi(backend.api, accounts: [_account]);
  serveSettings(backend.api);
  return panelApp(
    Scaffold(
      body: withSearch
          ? Column(
              children: [
                const TransactionsTopBarActions(),
                Expanded(child: TransactionsScreen(operationId: operationId)),
              ],
            )
          : TransactionsScreen(operationId: operationId),
    ),
    api: backend.api,
    locale: locale,
    theme: theme,
    overrides: [
      if (filters != null)
        transactionFiltersProvider.overrideWith(() => _PresetFilters(filters)),
    ],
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
  ThemeMode? theme,
  TransactionsApi? backend,
  String? operationId,
  TransactionFilters? filters,
  bool withSearch = false,
}) async {
  _useDesktopSurface(tester);
  await tester.pumpWidget(
    _wrap(
      backend:
          backend ??
          TransactionsApi(
            FakeApi(),
            items: items ?? [_transaction()],
            categories: _catalog,
            reviewTotal: reviewCount,
            netMinor: net,
            context: details ?? _details,
          ),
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

    testWidgets('a categorized row leads its category with its glyph', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [
          _transaction(id: 't1'),
          _transaction(id: 't2', category: null),
        ],
      );

      Finder inRow(String id, Finder matching) => find.descendant(
        of: find.byKey(Key('transactionRow-$id')),
        matching: matching,
      );
      expect(
        inRow('t1', find.byKey(const Key('transactionCategoryGlyph'))),
        findsOneWidget,
      );
      expect(
        inRow('t1', find.byKey(const Key('categoryLabelDot'))),
        findsNothing,
      );
      expect(inRow('t2', find.text('Non catégorisé')), findsOneWidget);
      expect(
        inRow('t2', find.byKey(const Key('transactionCategoryGlyph'))),
        findsNothing,
      );
    });

    for (final (locale, parent) in const [
      (Locale('fr'), 'Logement'),
      (Locale('en'), 'Housing'),
    ]) {
      testWidgets('a subcategory reads « parent › subcategory » in the row '
          'and the inspector (${locale.languageCode})', (tester) async {
        await _pump(tester, locale: locale);
        await _select(tester, 't1');

        final label = find.text(
          '$parent › Assurance habitation',
          findRichText: true,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('transactionRow-t1')),
            matching: label,
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('transactionInspector')),
            matching: label,
          ),
          findsOneWidget,
        );
      });
    }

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

    for (final (locale, clear, unset) in [
      (const Locale('fr'), 'Effacer la période', 'Depuis le début'),
      (const Locale('en'), 'Clear dates', 'All time'),
    ]) {
      testWidgets('an applied period is cleared in one click ($locale)', (
        tester,
      ) async {
        final api = FakeApi();
        await _pump(
          tester,
          locale: locale,
          backend: TransactionsApi(
            api,
            items: [_transaction()],
            categories: _catalog,
            context: _details,
          ),
          filters: TransactionFilters(
            dateFrom: DateTime(2026, 5),
            dateTo: DateTime(2026, 5, 31),
          ),
        );
        final period = find.byKey(const Key('transactionsPeriodFilter'));
        // The review count reads the same endpoint.
        Map<String, String>? listQuery() => api
            .callsTo('GET', '/transactions')
            .lastWhere((call) => call.query?['needs_review'] != 'true')
            .query;
        expect(find.text(unset), findsNothing);
        expect(listQuery(), containsPair('from', '2026-05-01'));

        await tester.tap(period);
        await tester.pumpAndSettle();
        await tester.tap(find.text(clear));
        await tester.pumpAndSettle();

        expect(find.byType(DateRangeModal), findsNothing);
        expect(find.text(unset), findsOneWidget);
        expect(listQuery(), isNot(contains('from')));
        expect(listQuery(), isNot(contains('to')));

        // Nothing is applied any more, whatever is typed: no button.
        await tester.tap(period);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('transactionsDateRangeFrom')),
          '01/03/2026',
        );
        await tester.pumpAndSettle();
        expect(find.byType(DateRangeModal), findsOneWidget);
        expect(find.text(clear), findsNothing);
      });
    }

    testWidgets('tapping the category opens the picker, which applies', (
      tester,
    ) async {
      final backend = TransactionsApi(
        FakeApi(),
        items: [_transaction(category: null)],
        categories: _catalog,
      );
      await _pump(tester, backend: backend);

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
      // Categories and their subcategories, each a category label led by
      // its glyph rather than the square dot (#709).
      final insurance = find.byKey(const Key('categoryPickerItem-c-insurance'));
      expect(insurance, findsOneWidget);
      expect(
        find.descendant(
          of: insurance,
          matching: find.byKey(const Key('categoryPickerGlyph')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('categoryPickerList')),
          matching: find.byKey(const Key('categoryLabelDot')),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('categoryPickerItem-c-insurance')));
      await tester.pumpAndSettle();

      expect(backend.patched.single.$1, 't1');
      expect(backend.patched.single.$2, {'category_id': 'c-insurance'});
      expect(find.byKey(const Key('categoryPickerSearchField')), findsNothing);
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
  });

  group('deep link', () {
    // In both languages: beside the inspector, the filter row still holds the
    // operation chip.
    for (final locale in const [Locale('fr'), Locale('en')]) {
      testWidgets('selects the operation and opens the inspector '
          '(${locale.languageCode})', (tester) async {
        await _pump(
          tester,
          items: [
            _transaction(),
            _transaction(id: 't2', merchant: 'Cafe du Port'),
          ],
          operationId: 't2',
          locale: locale,
        );

        expect(_container(tester).read(selectedTransactionProvider), 't2');
        expect(find.byKey(const Key('transactionInspector')), findsOneWidget);
        expect(
          find.byKey(const Key('transactionsOperationFilter')),
          findsOneWidget,
        );
      });
    }
  });

  group('coming back to the panel', () {
    // What changes while the panel is away, with an operation left selected.
    final changes = <String, void Function(ProviderContainer)>{
      'another panel narrowed it to a month': (container) => container
          .read(transactionFiltersProvider.notifier)
          .focusCategoryMonth(null, DateTime(2026, 5)),
      'the profile was replaced': (container) =>
          container.read(_replaceProfileProvider)(),
    };
    for (final MapEntry(key: change, value: apply) in changes.entries) {
      testWidgets('after $change shows the list', (tester) async {
        _useDesktopSurface(tester);
        final backend = TransactionsApi(
          FakeApi(),
          items: [_transaction()],
          categories: _catalog,
        );
        AccountsApi(backend.api, accounts: [_account]);
        serveSettings(backend.api);
        final open = ValueNotifier(true);
        addTearDown(open.dispose);
        await tester.pumpWidget(
          panelApp(
            Scaffold(
              body: ValueListenableBuilder(
                valueListenable: open,
                builder: (_, isOpen, _) =>
                    isOpen ? const TransactionsScreen() : const SizedBox(),
              ),
            ),
            api: backend.api,
          ),
        );
        await tester.pumpAndSettle();
        await _select(tester, 't1');
        final container = _container(tester);

        open.value = false;
        await tester.pumpAndSettle();
        apply(container);
        open.value = true;
        // A provider marked stale while the panel builds throws here.
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('transactionRow-t1')), findsOneWidget);
      });
    }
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

/// Reports a replaced profile, as a restore does.
final _replaceProfileProvider = Provider(
  (ref) =>
      () => ref.reportChange(DataChange.profile),
);

/// Filters already set when the panel opens.
class _PresetFilters extends TransactionFiltersNotifier {
  _PresetFilters(this.initial);

  final TransactionFilters initial;

  @override
  TransactionFilters build() => initial;
}
