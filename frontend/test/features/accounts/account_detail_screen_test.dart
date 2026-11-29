import 'dart:async';

import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/application/account_detail_controller.dart';
import 'package:bastide/features/accounts/application/accounts_controller.dart';
import 'package:bastide/features/accounts/application/settlement_rule_controller.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/domain/account_overview.dart';
import 'package:bastide/features/accounts/domain/settlement_rule.dart';
import 'package:bastide/features/accounts/presentation/account_detail_screen.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_modal.dart';
import 'package:bastide/core/widgets/bar_charts.dart';
import 'package:bastide/features/accounts/presentation/link_card_dialog.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/route_probe.dart';
import '../../support/fake_accounts_controller.dart';
import 'account_overview_fixtures.dart';

/// A euro amount as the panel formats it.
String _eur(int minor, {bool plus = false, String locale = 'fr'}) =>
    formatAmount(
      amountMinor: minor,
      currency: 'EUR',
      locale: locale,
      showPositiveSign: plus,
    );

Transaction _transaction(
  String id,
  int amountMinor, {
  String accountId = 'acc-1',
}) => Transaction(
  id: id,
  accountId: accountId,
  bookedDate: DateTime(2026, 10, 29),
  valueDate: null,
  amountMinor: amountMinor,
  currency: 'EUR',
  descriptionRaw: 'PRLV BOX INTERNET',
  descriptionClean: 'Box Internet',
  memo: null,
  merchant: null,
  category: null,
  categorizationSource: CategorizationSource.uncategorized,
  categorizationConfidence: null,
  needsReview: true,
  fitid: null,
  dedupHash: 'h-$id',
  createdAt: DateTime.utc(2026, 10, 30),
  updatedAt: DateTime.utc(2026, 10, 30),
);

List<Account> _accounts([List<Account> extra = const []]) => [
  accountFrom(accountJson()),
  accountFrom(
    accountJson(
      id: 'card-2',
      name: 'Carte Business',
      type: 'deferred_card',
      settlementAccountId: 'acc-1',
    ),
  ),
  ...extra,
];

/// A deferred card no account settles yet — the one the link action offers.
final _unlinkedCard = accountFrom(
  accountJson(id: 'card-3', name: 'Carte Voyage', type: 'deferred_card'),
);

Widget _wrap({
  required String accountId,
  FutureOr<AccountOverview> Function()? overview,
  List<Transaction> transactions = const [],
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  List<Account> extraAccounts = const [],
  FakeAccountsController? accounts,
  bool routed = false,
}) {
  return ProviderScope(
    // A failed read surfaces at once rather than after Riverpod's retries.
    retry: (_, _) => null,
    overrides: [
      accountsControllerProvider.overrideWith(
        () =>
            accounts ??
            FakeAccountsController(initialAccounts: _accounts(extraAccounts)),
      ),
      accountOverviewProvider.overrideWith(
        (ref, id) async =>
            overview == null ? Completer<AccountOverview>().future : overview(),
      ),
      recentAccountTransactionsProvider.overrideWith(
        (ref, id) async => transactions,
      ),
      settlementRuleProvider(
        'card-2',
      ).overrideWith((ref) async => const SettlementRuleState()),
    ],
    child: routed
        ? MaterialApp.router(
            locale: locale,
            theme: theme ?? AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: probeRouter(
              AccountDetailScreen(accountId: accountId),
            ),
          )
        : MaterialApp(
            locale: locale,
            theme: theme ?? AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: AccountDetailScreen(accountId: accountId)),
          ),
  );
}

Future<void> _pump(WidgetTester tester, Widget widget) async {
  // The content region beside the 252px sidebar, at the 1440px design width.
  tester.view.physicalSize = const Size(1188, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('an operation row opens Transactions on it', (tester) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => overviewFrom(checkingOverviewJson()),
        transactions: [_transaction('t1', -2999)],
        routed: true,
      ),
    );

    await tester.tap(find.byKey(const Key('transactionRow-t1')));
    await tester.pumpAndSettle();

    expect(
      probedLocation(tester.widget(find.byKey(const Key('routeProbe')))),
      '/transactions?operation=t1',
    );
  });

  testWidgets('a checking account shows its balance, stats and cards', (
    tester,
  ) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => overviewFrom(checkingOverviewJson()),
        transactions: [_transaction('t1', -2999)],
      ),
    );

    // The summary line: the balance on the last history day, then the
    // month's figures, neutral and signed.
    expect(find.text('Solde au 30\u00A0octobre 2026'), findsOneWidget);
    expect(find.text(_eur(348612, plus: true)), findsOneWidget);
    expect(find.text('Entrées en octobre'), findsOneWidget);
    expect(find.text(_eur(327000, plus: true)), findsOneWidget);
    expect(find.text('Sorties en octobre'), findsOneWidget);
    expect(find.text(_eur(-265795)), findsOneWidget);
    expect(find.text('Net'), findsOneWidget);
    expect(find.text(_eur(61205, plus: true)), findsOneWidget);
    expect(find.text('BNP Paribas · Courant'), findsOneWidget);
    expect(find.text('Historique depuis le 3\u00A0janv. 2025'), findsOneWidget);
    expect(find.text('dernier import le 28\u00A0oct.'), findsOneWidget);
    expect(find.text('Solde en fin de mois'), findsOneWidget);
    expect(find.byKey(const Key('accountDetailBalanceChart')), findsOneWidget);
    // Four month-ends rising in a row: said, because it is true.
    expect(
      find.text('Votre solde progresse depuis 4\u00A0mois.'),
      findsOneWidget,
    );
    expect(find.text('Cartes rattachées'), findsOneWidget);
    expect(find.text('Visa Premier'), findsOneWidget);
    expect(find.text('•••• 4821'), findsOneWidget);
    expect(find.text('Débit différé'), findsNWidgets(2));
    expect(find.text('Prélevé le 5\u00A0nov.'), findsOneWidget);
    expect(find.text('Opérations'), findsOneWidget);
    expect(find.text('Ouvrir dans Transactions'), findsOneWidget);
    // The second card has no rule: the chip offers the fix; the first does not.
    expect(
      find.byKey(const Key('accountDetailRuleMissing-card-2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('accountDetailRuleMissing-card-1')),
      findsNothing,
    );
    expect(find.text('Prélèvement non planifié'), findsOneWidget);
    expect(find.byKey(const Key('transactionRow-t1')), findsOneWidget);
  });

  testWidgets('an unlinked card is linked from the section and shows at once', (
    tester,
  ) async {
    final accounts = FakeAccountsController(
      initialAccounts: _accounts([_unlinkedCard]),
    );
    var reads = 0;
    AccountOverview overview() {
      reads++;
      final json = checkingOverviewJson();
      // Once linked, the backend lists the card among the account's own.
      if (accounts.linkCardCalls.isNotEmpty) {
        (json['linked_cards'] as List<dynamic>).add({
          'id': 'card-3',
          'name': 'Carte Voyage',
          'institution': 'BNP Paribas',
          'card_last_digits': '1234',
          'cycle_amount_minor': -4500,
          'next_debit_date': '2026-11-05',
          'issue': 'no_rule',
        });
      }
      return overviewFrom(json);
    }

    await _pump(
      tester,
      _wrap(accountId: 'acc-1', overview: overview, accounts: accounts),
    );
    expect(
      find.byKey(const Key('accountDetailLinkedCard-card-3')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('accountDetailLinkCard')));
    await tester.pumpAndSettle();
    expect(find.byType(LinkCardDialog), findsOneWidget);
    // The sentence naming the paying account is the header's lead.
    expect(
      find.descendant(
        of: find.byType(AppModal),
        matching: find.textContaining(
          'Choisissez la carte à débit différé dont le relevé mensuel',
        ),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<AppModal>(find.byType(AppModal)).subtitle,
      isA<Text>(),
    );

    await tester.tap(find.byKey(const Key('linkCardField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carte Voyage · BNP Paribas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('linkCardConfirmButton')));
    await tester.pumpAndSettle();

    expect(accounts.linkCardCalls, [
      (cardId: 'card-3', settlementAccountId: 'acc-1'),
    ]);
    expect(find.byType(LinkCardDialog), findsNothing);
    expect(reads, 2);
    expect(
      find.byKey(const Key('accountDetailLinkedCard-card-3')),
      findsOneWidget,
    );
    expect(find.text('Carte Voyage est liée à ce compte'), findsOneWidget);
    // Nothing left to link: the action goes with the last unlinked card.
    expect(find.byKey(const Key('accountDetailLinkCard')), findsNothing);
  });

  testWidgets('a deferred card shows its cycles and settlement account', (
    tester,
  ) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'card-1',
        overview: () => overviewFrom(cardOverviewJson()),
      ),
    );

    expect(find.text('Encours du cycle'), findsOneWidget);
    expect(find.text(_eur(-61240)), findsOneWidget);
    expect(find.text('Cycle précédent'), findsOneWidget);
    expect(find.text(_eur(-80360)), findsOneWidget);
    expect(find.text('Moyenne sur 6 cycles'), findsOneWidget);
    expect(find.text(_eur(-87318)), findsOneWidget);
    expect(find.text('Prélevé le'), findsOneWidget);
    expect(find.text('5\u00A0nov.'), findsOneWidget);
    expect(find.text('Dépenses par cycle'), findsOneWidget);
    expect(find.byKey(const Key('accountDetailCycleChart')), findsOneWidget);
    expect(find.byKey(const Key('accountDetailBalanceChart')), findsNothing);
    // The open cycle is not yet a fact: hatched.
    expect(
      tester.widget<SignedBarChart>(find.byType(SignedBarChart)).provisional,
      {3},
    );
    expect(find.text('Compte de règlement'), findsOneWidget);
    expect(
      find.byKey(const Key('accountDetailPayingAccount-acc-1')),
      findsOneWidget,
    );
    expect(
      find.text(
        'Libellé : CARTE X4821 · appliquée depuis le 5\u00A0févr. 2025',
      ),
      findsOneWidget,
    );
    expect(find.text('Modifier la règle'), findsOneWidget);
    expect(find.text('Cartes rattachées'), findsNothing);
  });

  testWidgets('a card without a rule says so and offers to set it up', (
    tester,
  ) async {
    final json = cardOverviewJson();
    json['card_settlement'] = {
      ...json['card_settlement'] as Map<String, dynamic>,
      'rule': null,
    };

    await _pump(
      tester,
      _wrap(accountId: 'card-1', overview: () => overviewFrom(json)),
    );

    expect(find.text('Règle de règlement à configurer'), findsOneWidget);
    expect(find.text('Configurer la règle'), findsOneWidget);
  });

  testWidgets('a card cycle chart follows the 6/12/all switch', (tester) async {
    final json = cardOverviewJson();
    final settlement = json['card_settlement'] as Map<String, dynamic>;
    // Twenty cycles: nineteen settled, then the open one.
    final cycles = [
      for (var month = 1; month <= 19; month++)
        {
          'settled_on': DateTime(
            2025,
            month,
            5,
          ).toIso8601String().substring(0, 10),
          'amount_minor': -50000 - month * 100,
        },
      {'settled_on': null, 'amount_minor': -12000},
    ];
    await _pump(
      tester,
      _wrap(
        accountId: 'card-1',
        overview: () => overviewFrom({
          ...json,
          'card_settlement': {...settlement, 'cycles': cycles},
        }),
      ),
    );
    int bars() => tester
        .widget<SignedBarChart>(find.byType(SignedBarChart))
        .values
        .length;

    expect(bars(), 12);

    await tester.tap(find.byKey(const Key('accountDetailRange-six')));
    await tester.pumpAndSettle();
    expect(bars(), 6);

    await tester.tap(find.byKey(const Key('accountDetailRange-all')));
    await tester.pumpAndSettle();
    expect(bars(), 20);
  });

  testWidgets('in English the dates run month-first', (tester) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        locale: const Locale('en'),
        overview: () => overviewFrom(checkingOverviewJson()),
      ),
    );

    expect(find.text('Balance on October\u00A030, 2026'), findsOneWidget);
    expect(find.text(_eur(348612, plus: true, locale: 'en')), findsOneWidget);
    expect(find.text('Money in, October'), findsOneWidget);
    expect(find.text('Month-end balance'), findsOneWidget);
  });

  testWidgets('a failed read offers a retry', (tester) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => Future<AccountOverview>.error(Exception('boom')),
      ),
    );

    expect(find.byKey(const Key('accountDetailRetryButton')), findsOneWidget);
  });
}
