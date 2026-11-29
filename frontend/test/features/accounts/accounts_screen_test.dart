import 'package:bastide/core/session/current_user_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/features/accounts/application/accounts_controller.dart';
import 'package:bastide/features/accounts/application/accounts_layout.dart';
import 'package:bastide/features/accounts/application/settlement_rule_controller.dart';
import 'package:bastide/features/accounts/data/accounts_layout_store.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/domain/card_settlement_status.dart';
import 'package:bastide/features/accounts/presentation/accounts_screen.dart';
import 'package:bastide/features/accounts/presentation/accounts_top_bar_actions.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_accounts_controller.dart';

// Invented figures only — see the root CLAUDE.md on real data.

final _now = DateTime(2026, 5, 20, 10, 30);

const _user = AuthUser(
  id: 'u1',
  email: 'amelie@example.com',
  displayName: 'Amélie',
  locale: 'fr',
  currency: 'EUR',
);

Account _account({
  String id = 'a1',
  String name = 'Compte courant',
  AccountType type = AccountType.checking,
  String institution = 'Banque Exemple',
  int balanceMinor = 123456,
  DateTime? lastImportAt,
  int monthChangeMinor = 0,
  String? settlementAccountId,
}) => Account(
  id: id,
  name: name,
  type: type,
  institution: institution,
  currency: 'EUR',
  settlementAccountId: settlementAccountId,
  openingBalanceMinor: balanceMinor,
  balanceMinor: balanceMinor,
  lastImportAt: lastImportAt,
  monthChangeMinor: monthChangeMinor,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// An in-memory [AccountsLayoutStore], per user like the real one.
class _MemoryLayoutStore implements AccountsLayoutStore {
  final groupings = <String, String>{};
  final collapsed = <String, List<String>>{};

  @override
  Future<String?> readGrouping(String userId) async => groupings[userId];

  @override
  Future<void> writeGrouping(String userId, String grouping) async =>
      groupings[userId] = grouping;

  @override
  Future<List<String>?> readCollapsed(String userId) async => collapsed[userId];

  @override
  Future<void> writeCollapsed(String userId, List<String> sectionIds) async =>
      collapsed[userId] = sectionIds;
}

Widget _wrap({
  required FakeAccountsController controller,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  List<CardSettlementIssue> settlements = const [],
  AccountsLayoutStore? store,
}) {
  return ProviderScope(
    overrides: [
      accountsControllerProvider.overrideWith(() => controller),
      cardSettlementStatusProvider.overrideWith((ref) async => settlements),
      currentUserProvider.overrideWithValue(_user),
      accountsLayoutStoreProvider.overrideWithValue(
        store ?? _MemoryLayoutStore(),
      ),
      accountsClockProvider.overrideWithValue(() => _now),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // The title-bar controls ride along in a 48 px row, as the shell
      // places them.
      home: const Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: AppSizes.titleBar,
              child: Row(children: [Spacer(), AccountsTopBarActions()]),
            ),
            Expanded(child: AccountsScreen()),
          ],
        ),
      ),
    ),
  );
}

Future<void> _pump(WidgetTester tester, Widget widget) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();
}

/// A mixed list: two checking accounts at two banks, a savings account, an
/// unlinked deferred card and a cash wallet.
List<Account> _mixed() => [
  _account(balanceMinor: 300000, institution: 'Banque Exemple'),
  _account(
    id: 'a2',
    name: 'Livret',
    type: AccountType.savings,
    institution: 'Caisse Locale',
    balanceMinor: 600000,
  ),
  _account(
    id: 'a3',
    name: 'Joint',
    institution: 'Caisse Locale',
    balanceMinor: 100000,
  ),
  _account(
    id: 'c1',
    name: 'Carte ••4821',
    type: AccountType.deferredCard,
    institution: 'Banque Exemple',
    balanceMinor: -20000,
  ),
  _account(
    id: 'w1',
    name: 'Porte-monnaie',
    type: AccountType.cash,
    institution: '',
    balanceMinor: 5000,
  ),
];

void main() {
  group('total line', () {
    testWidgets('a deferred card stays out of the total, as from net worth', (
      tester,
    ) async {
      await _pump(
        tester,
        _wrap(
          controller: FakeAccountsController(
            initialAccounts: [
              _account(balanceMinor: 100000),
              _account(
                id: 'c1',
                name: 'Carte',
                type: AccountType.deferredCard,
                balanceMinor: -32040,
              ),
            ],
          ),
        ),
      );

      final total = tester.widget<AmountText>(
        find.byKey(const Key('accountsTotalBalance')),
      );
      expect(total.amountMinor, 100000);
      expect(total.colorize, isFalse);
    });
  });

  group('by type', () {
    testWidgets('a section shows its subtotal and its share of the total', (
      tester,
    ) async {
      await _pump(
        tester,
        _wrap(controller: FakeAccountsController(initialAccounts: _mixed())),
      );

      // Positive subtotals: 4 000 + 6 000 + 50 = 10 050.
      final checking = tester.widget<AmountText>(
        find.byKey(const Key('accountSectionSubtotal-type:checking')),
      );
      expect(checking.amountMinor, 400000);
      expect(checking.colorize, isFalse);
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('accountSectionShare-type:checking')),
            )
            .data,
        '39,8\u00A0% du total',
      );
      // A negative group reads its share in absolute value.
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('accountSectionShare-type:deferredCard')),
            )
            .data,
        '2,0\u00A0% du total',
      );
    });

    testWidgets('renders in English', (tester) async {
      await _pump(
        tester,
        _wrap(
          locale: const Locale('en'),
          controller: FakeAccountsController(
            initialAccounts: [_account(lastImportAt: DateTime(2026, 5, 14))],
          ),
        ),
      );

      expect(find.text('Current accounts'), findsOneWidget);
      expect(find.text('Change in May'), findsOneWidget);
      expect(find.text('100.0% of total'), findsOneWidget);
      expect(find.text('May\u00A014, 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('collapsing', () {
    testWidgets('the header toggles the section and the choice is kept', (
      tester,
    ) async {
      final store = _MemoryLayoutStore();
      await _pump(
        tester,
        _wrap(
          controller: FakeAccountsController(initialAccounts: _mixed()),
          store: store,
        ),
      );

      await tester.tap(
        find.byKey(const Key('accountSectionHeader-type:checking')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('accountSectionClosed-type:checking')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('accountRow-a1')), findsNothing);
      expect(find.byKey(const Key('accountRow-a2')), findsOneWidget);
      expect(store.collapsed['u1'], ['type:checking']);

      await tester.tap(
        find.byKey(const Key('accountSectionHeader-type:checking')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('accountRow-a1')), findsOneWidget);
      expect(store.collapsed['u1'], isEmpty);
    });
  });

  group('by institution', () {
    testWidgets('the switch regroups by institution and is remembered', (
      tester,
    ) async {
      final store = _MemoryLayoutStore();
      await _pump(
        tester,
        _wrap(
          controller: FakeAccountsController(initialAccounts: _mixed()),
          store: store,
        ),
      );

      await tester.tap(find.byKey(const Key('accountsGroupingByInstitution')));
      await tester.pumpAndSettle();

      expect(store.groupings['u1'], 'institution');
      // By descending subtotal, « Sans établissement » last.
      final ids = [
        'institution:Caisse Locale',
        'institution:Banque Exemple',
        'institution:',
      ];
      final tops = [
        for (final id in ids)
          tester.getTopLeft(find.byKey(Key('accountSectionHeader-$id'))).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(find.text('Sans établissement'), findsOneWidget);
    });
  });

  group('states', () {
    for (final (locale, title, imports) in [
      ('fr', 'Ajoutez votre premier compte', 'Aller aux imports'),
      ('en', 'Add your first account', 'Go to imports'),
    ]) {
      testWidgets('the empty state offers to add or import ($locale)', (
        tester,
      ) async {
        await _pump(
          tester,
          _wrap(controller: FakeAccountsController(), locale: Locale(locale)),
        );

        expect(find.text(title), findsOneWidget);
        expect(
          find.byKey(const Key('emptyStateAddAccountButton')),
          findsOneWidget,
        );
        expect(find.text(imports), findsOneWidget);
        expect(find.byKey(const Key('accountsList')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('linked cards', () {
    List<Account> withTwoCards() => [
      _account(),
      _account(
        id: 'c1',
        name: 'Carte ••4821',
        type: AccountType.deferredCard,
        settlementAccountId: 'a1',
      ),
      _account(
        id: 'c2',
        name: 'Carte ••7310',
        type: AccountType.credit,
        settlementAccountId: 'a1',
      ),
      _account(
        id: 'c3',
        name: 'Carte ••5902',
        type: AccountType.credit,
        balanceMinor: -2500,
      ),
    ];

    testWidgets('archiving a card from the menu archives that card', (
      tester,
    ) async {
      final controller = FakeAccountsController(
        initialAccounts: withTwoCards(),
      );
      await _pump(tester, _wrap(controller: controller));

      await tester.tap(find.byKey(const Key('accountLinkedCards-a1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('linkedCard-c1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('linkedCardArchive-c1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accountArchiveConfirmButton')));
      await tester.pumpAndSettle();

      expect(controller.archiveCalls, ['c1']);
    });
  });
}
