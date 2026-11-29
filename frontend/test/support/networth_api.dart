import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/networth/domain/networth_summary.dart';
import 'package:bastide/features/properties/domain/property.dart';

import 'fake_api.dart';

String _day(DateTime date) => date.toIso8601String().substring(0, 10);

String _monthKey(DateTime month) =>
    '${month.year.toString().padLeft(4, '0')}-'
    '${month.month.toString().padLeft(2, '0')}';

/// A [NetWorthSummary] as `GET /networth/summary` sends it.
Map<String, dynamic> networthSummaryJson(NetWorthSummary summary) => {
  'assets': {
    'accounts_minor': summary.accountsMinor,
    'properties_minor': summary.propertiesMinor,
    'investments_minor': summary.investmentsMinor,
  },
  'liabilities': {'mortgages_minor': summary.mortgagesMinor},
  'net_worth_minor': summary.netWorthMinor,
  'composition': [
    for (final entry in summary.composition)
      {
        'group': entry.group.wireValue,
        'key': entry.key,
        'amount_minor': entry.amountMinor,
        'share_bps': entry.shareBps,
      },
  ],
  'month_delta_minor': summary.monthDeltaMinor,
  'series': [
    for (final point in summary.series)
      {
        'month': _monthKey(point.month),
        'net_worth_minor': point.netWorthMinor,
        'source': point.declared ? 'declared' : 'ledger',
      },
  ],
  'property_values_held_flat': summary.propertyValuesHeldFlat,
  'valued_on_oldest': summary.valuedOnOldest == null
      ? null
      : _day(summary.valuedOnOldest!),
  'currency': summary.currency,
};

Map<String, dynamic> declaredJson(DeclaredBalance balance) => {
  'month': _monthKey(balance.month),
  'amount_minor': balance.amountMinor,
  'currency': balance.currency,
  'superseded': balance.superseded,
};

/// A [Property] as `/properties` sends it.
Map<String, dynamic> propertyJson(Property property) => {
  'id': property.id,
  'label': property.label,
  'address': property.address,
  'kind': property.kind.wireValue,
  'market_value_minor': property.marketValueMinor,
  'valued_on': _day(property.valuedOn),
  'ownership_bps': property.ownershipBps,
  'acquisition_price_minor': property.acquisitionPriceMinor,
  'acquired_on': property.acquiredOn == null
      ? null
      : _day(property.acquiredOn!),
  'archived': property.archived,
  'currency': property.currency,
  'user_share_value_minor': property.userShareValueMinor,
  'acquisition_delta_minor': property.acquisitionDeltaMinor,
};

/// The `/properties` endpoints over in-memory properties: archiving and
/// restoring move a property between the live and the archived reads.
class PropertiesApi {
  PropertiesApi(
    this.api, {
    List<Property> properties = const [],
    List<Property> archived = const [],
    bool failSave = false,
  }) : properties = [
         for (final property in [...properties, ...archived])
           propertyJson(property),
       ] {
    api.on('GET', '/properties', (call) {
      final archivedOnly = call.query?['archived'] == 'true';
      return [
        for (final property in this.properties)
          if (property['archived'] == archivedOnly) property,
      ];
    });
    api.on('POST', '/properties', (call) {
      if (failSave) throw _failure;
      final created = {
        'id': 'property-${this.properties.length + 1}',
        'address': null,
        'acquisition_price_minor': null,
        'acquired_on': null,
        'archived': false,
        'currency': 'EUR',
        'acquisition_delta_minor': null,
        ...call.json,
        'user_share_value_minor': call.json['market_value_minor'],
      };
      this.properties.add(created);
      return created;
    });
    api.on('PATCH', '/properties/:id', (call) {
      if (failSave) throw _failure;
      return _find(call.params['id']!)..addAll(call.json);
    });
    api.on('DELETE', '/properties/:id', (call) {
      _find(call.params['id']!)['archived'] = true;
      return null;
    });
  }

  static const _failure = ApiFailure(code: 'VALIDATION_ERROR', message: 'no');

  final FakeApi api;
  final List<Map<String, dynamic>> properties;

  Map<String, dynamic> _find(String id) =>
      properties.firstWhere((property) => property['id'] == id);

  List<Map<String, dynamic>> get created => [
    for (final call in api.callsTo('POST', '/properties')) call.json,
  ];

  List<(String, Map<String, dynamic>)> get patched => [
    for (final call in api.callsTo('PATCH', '/properties/:id'))
      (call.params['id']!, call.json),
  ];

  List<String> get archivedIds => [
    for (final call in api.callsTo('DELETE', '/properties/:id'))
      call.params['id']!,
  ];
}

/// The net worth summary (with the loan count it reads beside it) and the
/// declared month-end totals, which saving and removing change.
class NetworthApi {
  NetworthApi(
    this.api, {
    required NetWorthSummary summary,
    List<DeclaredBalance> declared = const [],
    bool failSummary = false,
    bool failDeclare = false,
  }) : declared = [for (final balance in declared) declaredJson(balance)] {
    api.on('GET', '/networth/summary', (_) {
      if (failSummary) {
        throw const ApiFailure(code: 'INTERNAL_ERROR', message: 'boom');
      }
      return networthSummaryJson(summary);
    });
    api.reply('GET', '/mortgages/summary', {
      'active_count': summary.activeLoanCount,
    });
    api.on('GET', '/networth/declared', (_) => this.declared);
    api.on('PUT', '/networth/declared/:month', (call) {
      if (failDeclare) {
        throw const ApiFailure(
          code: 'DECLARED_MONTH_INVALID',
          message: 'That month cannot be declared.',
        );
      }
      final month = call.params['month']!;
      this.declared
        ..removeWhere((entry) => entry['month'] == month)
        ..add({
          'month': month,
          'amount_minor': call.json['amount_minor'],
          'currency': 'EUR',
          'superseded': false,
        })
        ..sort(
          (a, b) => (a['month'] as String).compareTo(b['month'] as String),
        );
      return this.declared.firstWhere((entry) => entry['month'] == month);
    });
    api.on('DELETE', '/networth/declared/:month', (call) {
      this.declared.removeWhere(
        (entry) => entry['month'] == call.params['month'],
      );
      return null;
    });
  }

  final FakeApi api;
  final List<Map<String, dynamic>> declared;

  /// The `(month, amount)` of every total saved.
  List<(String, int)> get declaredWrites => [
    for (final call in api.callsTo('PUT', '/networth/declared/:month'))
      (call.params['month']!, call.json['amount_minor'] as int),
  ];

  List<String> get removed => [
    for (final call in api.callsTo('DELETE', '/networth/declared/:month'))
      call.params['month']!,
  ];
}
