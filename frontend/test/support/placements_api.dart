import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/clock/clock_provider.dart';
import 'package:bastide/features/placements/domain/investment.dart';
import 'package:flutter_riverpod/misc.dart';

import 'fake_api.dart';
import 'placements_fixtures.dart';

String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);

/// An [Investment] as `/investments` sends it.
Map<String, dynamic> investmentJson(Investment investment) => {
  'id': investment.id,
  'name': investment.name,
  'institution': investment.institution,
  'envelope': investment.envelope.wireValue,
  'opened_on': _day(investment.openedOn),
  'closed_on': _day(investment.closedOn),
  'currency': investment.currency,
  'paid_in_minor': investment.paidInMinor,
  'withdrawn_minor': investment.withdrawnMinor,
  'net_payments_minor': investment.netPaymentsMinor,
  'last_value_minor': investment.lastValueMinor,
  'last_valued_on': _day(investment.lastValuedOn),
  'unrealised_gain_minor': investment.unrealisedGainMinor,
  'gain_bps': investment.gainBps,
  'value_stale': investment.valueStale,
  'age_months': investment.ageMonths,
  'payment_ceiling_minor': investment.paymentCeilingMinor,
  'milestone_years': investment.milestoneYears,
  'milestone_on': _day(investment.milestoneOn),
  'milestone_reached': investment.milestoneReached,
  'movement_count': investment.movementCount,
  'linked_movement_count': investment.linkedMovementCount,
};

/// An [InvestmentDetail] as `GET /investments/{id}` sends it.
Map<String, dynamic> investmentDetailJson(InvestmentDetail detail) => {
  ...investmentJson(detail.investment),
  'movements': [
    for (final movement in detail.movements)
      {
        'id': movement.id,
        'investment_id': movement.investmentId,
        'occurred_on': _day(movement.occurredOn),
        'amount_minor': movement.amountMinor,
        'note': movement.note,
        'transaction_id': movement.transactionId,
      },
  ],
  'valuations': [
    for (final valuation in detail.valuations)
      {
        'id': valuation.id,
        'investment_id': valuation.investmentId,
        'valued_on': _day(valuation.valuedOn),
        'value_minor': valuation.valueMinor,
        'note': valuation.note,
      },
  ],
};

Map<String, dynamic> investmentSummaryJson(InvestmentSummary summary) => {
  'open_count': summary.openCount,
  'closed_count': summary.closedCount,
  'declared_value_minor': summary.declaredValueMinor,
  'net_payments_minor': summary.netPaymentsMinor,
  'unrealised_gain_minor': summary.unrealisedGainMinor,
  'gain_bps': summary.gainBps,
  'valued_count': summary.valuedCount,
  'stale_count': summary.staleCount,
  'last_valued_on': _day(summary.lastValuedOn),
  'currency': summary.currency,
};

/// The `/investments` endpoints over in-memory placements; a placement's
/// detail is [details] for its id, or the fixture history of [testDetail].
class PlacementsApi {
  PlacementsApi(
    this.api, {
    List<Investment> investments = const [],
    InvestmentSummary? summary,
    Map<String, InvestmentDetail> details = const {},
    bool failLoad = false,
  }) : investments = [for (final i in investments) investmentJson(i)] {
    final known = {
      for (final investment in investments) investment.id: investment,
    };
    Map<String, dynamic> detail(String id) {
      final history =
          details[id] ??
          (known[id] == null ? null : testDetail(investment: known[id]));
      return {
        'movements': <Object>[],
        'valuations': <Object>[],
        if (history != null) ...investmentDetailJson(history),
        ..._find(id),
      };
    }

    api.on('GET', '/investments', (_) {
      if (failLoad) throw ApiFailure.unknown();
      return this.investments;
    });
    // Registered before the summary: a later route wins, and `summary` is no id.
    api.on('GET', '/investments/:id', (call) => detail(call.params['id']!));
    api.reply(
      'GET',
      '/investments/summary',
      investmentSummaryJson(summary ?? testInvestmentSummary()),
    );
    api.on('POST', '/investments', (call) {
      final created = {
        ...investmentJson(testInvestment(id: 'new')),
        'name': call.json['name'],
        'institution': call.json['institution'],
        'envelope': call.json['envelope'],
        'opened_on': call.json['opened_on'],
      };
      this.investments.add(created);
      return {...created, 'movements': <Object>[], 'valuations': <Object>[]};
    });
    api.on('PATCH', '/investments/:id', (call) {
      _find(call.params['id']!).addAll(call.json);
      return detail(call.params['id']!);
    });
    api.on('DELETE', '/investments/:id', (call) {
      this.investments.remove(_find(call.params['id']!));
      return null;
    });
    api.on('POST', '/investments/:id/close', (call) {
      _find(call.params['id']!)['closed_on'] = call.json['closed_on'];
      return detail(call.params['id']!);
    });
    api.on('POST', '/investments/:id/reopen', (call) {
      _find(call.params['id']!)['closed_on'] = null;
      return detail(call.params['id']!);
    });
    api.reply('GET', '/investments/:id/link-candidates', <Object>[]);
    for (final path in ['movements', 'valuations']) {
      api
        ..reply('POST', '/investments/:id/$path')
        ..reply('PATCH', '/investments/:id/$path/:entryId')
        ..reply('DELETE', '/investments/:id/$path/:entryId');
    }
  }

  final FakeApi api;
  final List<Map<String, dynamic>> investments;

  Map<String, dynamic> _find(String id) =>
      investments.firstWhere((investment) => investment['id'] == id);

  List<(String, Map<String, dynamic>)> _bodies(String method, String path) => [
    for (final call in api.callsTo(method, path))
      (call.params['id']!, call.json),
  ];

  List<Map<String, dynamic>> get created => [
    for (final call in api.callsTo('POST', '/investments')) call.json,
  ];

  List<(String, Map<String, dynamic>)> get valuations =>
      _bodies('POST', '/investments/:id/valuations');

  List<(String, Map<String, dynamic>)> get movements =>
      _bodies('POST', '/investments/:id/movements');

  List<(String, Map<String, dynamic>)> get closes =>
      _bodies('POST', '/investments/:id/close');

  List<String> get deletedIds => [
    for (final call in api.callsTo('DELETE', '/investments/:id'))
      call.params['id']!,
  ];
}

/// The panel's providers: the API, faked, and the clock, pinned to
/// [today] ([placementsToday] by default).
List<Override> placementsOverrides(
  PlacementsApi placements, {
  DateTime? today,
}) => [
  apiClientProvider.overrideWithValue(placements.api),
  clockProvider.overrideWithValue(() => today ?? placementsToday),
];
