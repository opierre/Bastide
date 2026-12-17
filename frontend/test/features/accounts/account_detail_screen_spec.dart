import 'dart:async';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/account_detail_screen.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/theme/text_size_preference.dart';
import 'package:bastide/core/widgets/app_modal.dart';
import 'package:bastide/core/widgets/bar_charts.dart';
import 'package:bastide/core/widgets/chart_frame.dart';
import 'package:bastide/core/widgets/chart_scale.dart';
import 'package:bastide/features/accounts/presentation/link_card_dialog.dart';
import 'package:bastide/features/accounts/presentation/settlement_rule_dialog.dart';
import 'package:bastide/features/auth/application/current_user_provider.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/route_probe.dart';
import '../../support/accounts_api.dart' hide accountJson;
import '../../support/fake_api.dart';
import '../../support/keyboard.dart';
import '../../support/transactions_api.dart';
import '../../support/pump_panel.dart';
import 'account_overview_fixtures.dart';

/// A euro amount as the panel formats it.
String _eur(int minor, {bool plus = false, String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(minor, currency: 'EUR', signed: plus);

/// The figures [chart] writes beside its gridlines, top to bottom as the user
/// reads them: the frame's ticks through its own label.
List<String> _axisFigures(WidgetTester tester, Finder chart) {
  final frame = tester.widget<ChartFrame>(
    find.descendant(of: chart, matching: find.byType(ChartFrame)),
  );
  final scale =
      frame.scale ??
      ChartScale.of(
        frame.scaleValues,
        intervals: frame.gridlines,
        minStep: frame.minStep,
      );
  return scale.ticks.map(frame.valueLabel!).toList();
}

Transaction _transaction(
  String id,
  int amountMinor, {
  String accountId = 'acc-1',
  TransactionCategory? category,
  DateTime? bookedDate,
}) => Transaction(
  id: id,
  accountId: accountId,
  bookedDate: bookedDate ?? DateTime(2026, 10, 29),
  valueDate: null,
  amountMinor: amountMinor,
  currency: 'EUR',
  descriptionRaw: 'PRLV BOX INTERNET',
  descriptionClean: 'Box Internet',
  memo: null,
  merchant: null,
  category: category,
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
  FutureOr<Map<String, dynamic>> Function()? overview,
  List<Transaction> transactions = const [],
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  List<Account> extraAccounts = const [],
  AccountsApi? accounts,
  bool routed = false,
  TextSizePreference textSize = TextSizePreference.large,
}) {
  final backend =
      accounts ?? AccountsApi(FakeApi(), accounts: _accounts(extraAccounts));
  final api = backend.api;
  api.on(
    'GET',
    '/accounts/:id/overview',
    (_) => overview == null ? Completer<Object?>().future : overview(),
  );
  serveTransactions(api, transactions);
  api.reply('GET', '/accounts/card-2/settlement-rule', {
    'rule': null,
    'suggested_pattern': null,
    'suggested_applies_from': null,
  });
  // A failed read surfaces at once rather than after Riverpod's retries.
  Duration? noRetry(int _, Object _) => null;
  final overrides = [
    currentUserProvider.overrideWithValue(
      AuthUser(
        id: 'u1',
        email: 'camille@example.com',
        displayName: 'Camille',
        locale: locale.languageCode,
        currency: 'EUR',
        textSize: textSize,
      ),
    ),
  ];
  return routed
      ? routedPanelApp(
          probeRouter(AccountDetailScreen(accountId: accountId)),
          api: api,
          locale: locale,
          theme: theme,
          overrides: overrides,
          retry: noRetry,
        )
      : panelApp(
          Scaffold(body: AccountDetailScreen(accountId: accountId)),
          api: api,
          locale: locale,
          theme: theme,
          overrides: overrides,
          retry: noRetry,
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
    final accounts = AccountsApi(FakeApi(), accounts: _accounts());
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => checkingOverviewJson(),
        transactions: [_transaction('t1', -2999)],
        accounts: accounts,
        routed: true,
      ),
    );

    // The list asks for the rows it shows, the linked cards' among them.
    expect(accounts.api.callsTo('GET', '/transactions').single.query, {
      'page': '1',
      'limit': '8',
      'account_id': 'acc-1',
      'include_linked_cards': 'true',
    });

    await tester.tap(find.byKey(const Key('transactionRow-t1')));
    await tester.pumpAndSettle();

    expect(
      probedLocation(tester.widget(find.byKey(const Key('routeProbe')))),
      '/transactions?operation=t1',
    );
  });

  testWidgets('every operation shows its day, month and year, never cut off', (
    tester,
  ) async {
    // The tests' stand-in font is far wider than Geist. It is loaded under
    // another name, so the specs sharing this isolate keep the stand-in.
    const measured = 'Geist measured';
    final font = FontLoader(measured)
      ..addFont(rootBundle.load('assets/fonts/Geist/static/Geist-Regular.ttf'));
    await tester.runAsync(font.load);

    for (final (locale, march) in const [
      (Locale('fr'), '28\u00A0mars 2026'),
      (Locale('en'), 'Mar\u00A028, 2026'),
    ]) {
      for (final textSize in TextSizePreference.values) {
        await tester.pumpWidget(const SizedBox());
        await _pump(
          tester,
          _wrap(
            accountId: 'acc-1',
            overview: () => checkingOverviewJson(),
            transactions: [
              for (var month = 1; month <= 12; month++)
                _transaction(
                  't$month',
                  -2999,
                  bookedDate: DateTime(2026, month, 28),
                ),
            ],
            locale: locale,
            textSize: textSize,
          ),
        );

        Finder date(int month) => find.descendant(
          of: find.byKey(Key('transactionRow-t$month')),
          matching: find.textContaining('2026'),
        );
        expect(tester.widget<Text>(date(3)).data, march);

        for (var month = 1; month <= 12; month++) {
          final shown = tester.renderObject<RenderParagraph>(
            find.descendant(of: date(month), matching: find.byType(RichText)),
          );
          final span = shown.text as TextSpan;
          final painter = TextPainter(
            text: TextSpan(
              text: span.toPlainText(),
              style: span.style!.copyWith(fontFamily: measured),
            ),
            textDirection: TextDirection.ltr,
            textScaler: shown.textScaler,
          )..layout();
          expect(
            painter.width,
            lessThanOrEqualTo(shown.constraints.maxWidth),
            reason: '${span.toPlainText()} $textSize',
          );
          painter.dispose();
        }
      }
    }
  });

  testWidgets('each operation shows its category glyph; an uncategorized '
      'one keeps its label', (tester) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => checkingOverviewJson(),
        transactions: [
          _transaction(
            't1',
            -2999,
            category: const TransactionCategory(
              id: 'c-groceries',
              name: 'category.food.groceries',
              kind: 'expense',
              icon: 'shopping-cart',
              color: 'cat1',
            ),
          ),
          _transaction('t2', -1500),
        ],
      ),
    );

    Finder inRow(String id, Finder matching) => find.descendant(
      of: find.byKey(Key('transactionRow-$id')),
      matching: matching,
    );
    expect(
      inRow('t1', find.byKey(const Key('operationCategoryGlyph'))),
      findsOneWidget,
    );
    expect(
      inRow('t1', find.byKey(const Key('categoryLabelDot'))),
      findsNothing,
    );
    expect(inRow('t2', find.text('Non catégorisé')), findsOneWidget);
    expect(
      inRow('t2', find.byKey(const Key('operationCategoryGlyph'))),
      findsNothing,
    );
  });

  testWidgets('a checking account shows its balance, stats and cards', (
    tester,
  ) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => checkingOverviewJson(),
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

  testWidgets('Tab reaches the missing-rule link and Enter opens the rule', (
    tester,
  ) async {
    await _pump(
      tester,
      _wrap(accountId: 'acc-1', overview: () => checkingOverviewJson()),
    );
    await tester.pumpAndSettle();

    await tabTo(
      tester,
      find.byKey(const Key('accountDetailRuleMissing-card-2')),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.byType(SettlementRuleDialog), findsOneWidget);
  });

  testWidgets('an unlinked card is linked from the section and shows at once', (
    tester,
  ) async {
    final accounts = AccountsApi(
      FakeApi(),
      accounts: _accounts([_unlinkedCard]),
    );
    var reads = 0;
    Map<String, dynamic> overview() {
      reads++;
      final json = checkingOverviewJson();
      // Once linked, the backend lists the card among the account's own.
      if (accounts.patched.isNotEmpty) {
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
      return json;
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

    expect(accounts.patched.single.$1, 'card-3');
    expect(accounts.patched.single.$2, {'settlement_account_id': 'acc-1'});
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

  testWidgets('a deferred card averages its cycles, a half cent away from 0', (
    tester,
  ) async {
    final overview = cardOverviewJson();
    (overview['card_settlement'] as Map<String, dynamic>)['cycles'] = [
      {'settled_on': '2026-09-05', 'amount_minor': -80002},
      {'settled_on': '2026-10-05', 'amount_minor': -80001},
      {'settled_on': null, 'amount_minor': -61240},
    ];
    await _pump(tester, _wrap(accountId: 'card-1', overview: () => overview));

    expect(find.text('Moyenne sur 6 cycles'), findsOneWidget);
    // -80001.5 cents rounds to -80002, not -80001.
    expect(find.text(_eur(-80002)), findsOneWidget);
  });

  testWidgets('a deferred card shows its cycles and settlement account', (
    tester,
  ) async {
    await _pump(
      tester,
      _wrap(accountId: 'card-1', overview: () => cardOverviewJson()),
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

  for (final locale in const [Locale('fr'), Locale('en')]) {
    testWidgets('a card\'s spending axis writes its amounts with a minus sign '
        '(${locale.languageCode})', (tester) async {
      await _pump(
        tester,
        _wrap(
          accountId: 'card-1',
          overview: () => cardOverviewJson(),
          locale: locale,
        ),
      );

      final figures = _axisFigures(
        tester,
        find.byKey(const Key('accountDetailCycleChart')),
      );
      // Every cycle is an outflow, so the axis runs below zero.
      final negative = figures.where((figure) => figure.contains('−'));
      expect(negative, isNotEmpty);
      expect(figures.where((figure) => figure.contains('-')), isEmpty);
    });
  }

  testWidgets('a card without a rule says so and offers to set it up', (
    tester,
  ) async {
    final json = cardOverviewJson();
    json['card_settlement'] = {
      ...json['card_settlement'] as Map<String, dynamic>,
      'rule': null,
    };

    await _pump(tester, _wrap(accountId: 'card-1', overview: () => json));

    expect(find.text('Règle de règlement à configurer'), findsOneWidget);
    expect(find.text('Configurer la règle'), findsOneWidget);
  });

  testWidgets('a failed read offers a retry', (tester) async {
    await _pump(
      tester,
      _wrap(
        accountId: 'acc-1',
        overview: () => throw const ApiFailure(code: 'X', message: 'boom'),
      ),
    );

    expect(find.byKey(const Key('accountDetailRetryButton')), findsOneWidget);
  });
}
