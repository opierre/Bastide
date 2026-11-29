import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/domain/account_overview.dart';
import 'package:bastide/features/accounts/domain/card_settlement_status.dart';

import 'fake_api.dart';

String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);

/// An [Account] as `GET /accounts` sends it.
Map<String, dynamic> accountJson(Account account) => {
  'id': account.id,
  'name': account.name,
  'type': account.type.wireValue,
  'institution': account.institution,
  'currency': account.currency,
  'ofx_account_id': account.ofxAccountId,
  'settlement_account_id': account.settlementAccountId,
  'opening_balance_minor': account.openingBalanceMinor,
  'balance_minor': account.balanceMinor,
  'last_transaction_date': _day(account.lastTransactionDate),
  'last_import_at': account.lastImportAt?.toIso8601String(),
  'month_change_minor': account.monthChangeMinor,
  'archived': account.archived,
  'created_at': account.createdAt.toIso8601String(),
  'updated_at': account.updatedAt.toIso8601String(),
};

Map<String, dynamic> settlementIssueJson(CardSettlementIssue issue) => {
  'account_id': issue.accountId,
  'issue': issue.kind.wire,
  'amount_minor': issue.amountMinor,
  'count': issue.count,
  'since': _day(issue.since),
};

/// An [AccountOverview] as `GET /accounts/{id}/overview` sends it.
Map<String, dynamic> overviewJson(AccountOverview overview) {
  final settlement = overview.settlement;
  return {
    'account': accountJson(overview.account),
    'card_last_digits': settlement?.cardLastDigits,
    'first_transaction_date': _day(overview.firstTransactionDate),
    'last_import_at': overview.lastImportAt?.toIso8601String(),
    'balance_history': [
      for (final point in overview.balanceHistory)
        {'as_of': _day(point.monthEnd), 'balance_minor': point.balanceMinor},
    ],
    'period': {
      'since': _day(overview.period.since),
      'change_minor': overview.period.changeMinor,
      'inflow_minor': overview.period.inflowMinor,
      'outflow_minor': overview.period.outflowMinor,
      'consecutive_rising_months': overview.period.consecutiveRisingMonths,
    },
    'month': {
      'since': _day(overview.month.since),
      'inflow_minor': overview.month.inflowMinor,
      'outflow_minor': overview.month.outflowMinor,
    },
    'linked_cards': [
      for (final card in overview.linkedCards)
        {
          'id': card.accountId,
          'name': card.name,
          'institution': card.institution,
          'card_last_digits': card.cardLastDigits,
          'cycle_amount_minor': card.cycleMinor,
          'next_debit_date': _day(card.nextDebitDate),
          'issue': card.hasRule ? null : 'no_rule',
        },
    ],
    'card_settlement': settlement == null
        ? null
        : {
            'settlement_account_id': settlement.payingAccountId,
            'rule': settlement.rule == null
                ? null
                : {
                    'pattern': settlement.rule!.pattern,
                    'enabled': settlement.rule!.enabled,
                    'applies_from': _day(settlement.rule!.appliesFrom),
                  },
            'cycles': [
              for (final cycle in settlement.cycles)
                {
                  'settled_on': _day(cycle.settledOn),
                  'amount_minor': cycle.amountMinor,
                },
            ],
            'next_debit_date': _day(settlement.nextDebitDate),
          },
  };
}

/// The `/accounts` endpoints over an in-memory list: create, edit, link and
/// archive change what the next `GET /accounts` returns.
class AccountsApi {
  AccountsApi(
    this.api, {
    List<Account> accounts = const [],
    List<CardSettlementIssue> settlements = const [],
  }) : accounts = [for (final account in accounts) accountJson(account)] {
    api.on(
      'GET',
      '/accounts',
      (_) => [
        for (final account in this.accounts)
          if (account['archived'] != true) account,
      ],
    );
    api.on('POST', '/accounts', (call) {
      final body = call.json;
      final created = {
        'id': 'created-${this.accounts.length + 1}',
        'currency': 'EUR',
        'ofx_account_id': null,
        'settlement_account_id': null,
        'last_transaction_date': null,
        'last_import_at': null,
        'month_change_minor': 0,
        'archived': false,
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
        ...body,
        'balance_minor': body['opening_balance_minor'],
      };
      this.accounts.add(created);
      return created;
    });
    api.on('PATCH', '/accounts/:id', (call) {
      final account = _find(call.params['id']!);
      account.addAll(call.json);
      return account;
    });
    api.on('DELETE', '/accounts/:id', (call) {
      _find(call.params['id']!)['archived'] = true;
      return null;
    });
    api.on(
      'GET',
      '/accounts/settlement-status',
      (_) => {
        'cards': [for (final issue in settlements) settlementIssueJson(issue)],
      },
    );
  }

  final FakeApi api;

  /// The accounts as the backend holds them, wire-shaped.
  final List<Map<String, dynamic>> accounts;

  Map<String, dynamic> _find(String id) =>
      accounts.firstWhere((account) => account['id'] == id);

  /// The bodies of every `POST /accounts`.
  List<Map<String, dynamic>> get created => [
    for (final call in api.callsTo('POST', '/accounts')) call.json,
  ];

  /// The `(id, body)` of every `PATCH /accounts/{id}`.
  List<(String, Map<String, dynamic>)> get patched => [
    for (final call in api.callsTo('PATCH', '/accounts/:id'))
      (call.params['id']!, call.json),
  ];

  /// The ids of every archived account, in order.
  List<String> get archived => [
    for (final call in api.callsTo('DELETE', '/accounts/:id'))
      call.params['id']!,
  ];
}
