import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/domain/recurring_summary.dart';
import 'package:bastide/features/recurring/domain/series_preview.dart';

import 'fake_api.dart';
import 'recurring_fixtures.dart';
import 'transactions_api.dart' show categoryJson;

String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);

/// A [RecurringSeries] as `/recurring` sends it.
Map<String, dynamic> seriesJson(RecurringSeries series) => {
  'id': series.id,
  'account_id': series.accountId,
  'label': series.label,
  'category_id': series.categoryId,
  'cadence': series.cadence.wireValue,
  'median_interval_days': series.medianIntervalDays,
  'expected_amount_minor': series.expectedAmountMinor,
  'currency': series.currency,
  'first_seen_date': _day(series.firstSeenDate),
  'last_seen_date': _day(series.lastSeenDate),
  'next_expected_date': _day(series.nextExpectedDate),
  'occurrence_count': series.occurrenceCount,
  'status': series.status.wireValue,
  'is_manual': series.isManual,
  'archived': series.isArchived,
  'price_change_minor': series.priceChangeMinor,
  'price_changed_at': _day(series.priceChangedAt),
  'logo_rule_id': series.logo?.ruleId,
  'logo_updated_at': series.logo?.updatedAt.toIso8601String(),
};

/// A [RecurringSummary] as `GET /recurring/summary` sends it.
Map<String, dynamic> recurringSummaryJson(RecurringSummary summary) => {
  'monthly_total_minor': summary.monthlyTotalMinor,
  'active_count': summary.activeCount,
  'cancelled_count': summary.cancelledCount,
  'cadence_counts': {
    for (final entry in summary.cadenceCounts.entries)
      entry.key.wireValue: entry.value,
  },
  'next_charge': summary.nextCharge == null
      ? null
      : {
          'series_id': summary.nextCharge!.seriesId,
          'label': summary.nextCharge!.label,
          'amount_minor': summary.nextCharge!.amountMinor,
          'due_on': _day(summary.nextCharge!.dueOn),
        },
  'price_increases': [
    for (final rise in summary.priceIncreases)
      {
        'series_id': rise.seriesId,
        'delta_minor': rise.deltaMinor,
        'changed_at': _day(rise.changedAt),
      },
  ],
  'missed': [
    for (final missed in summary.missed)
      {
        'series_id': missed.seriesId,
        'expected_on': _day(missed.expectedOn),
        'days_late': missed.daysLate,
      },
  ],
  'currency': summary.currency,
};

/// A [SeriesDetail] as `GET /recurring/{id}` sends it.
Map<String, dynamic> seriesDetailJson(SeriesDetail detail) => {
  ...seriesJson(detail.series),
  'occurrences': [
    for (final occurrence in detail.occurrences)
      {
        'id': occurrence.id,
        'transaction': {
          'id': occurrence.transactionId,
          'booked_date': _day(occurrence.bookedDate),
          'amount_minor': occurrence.amountMinor,
          'currency': occurrence.currency,
        },
      },
  ],
};

/// A [PreviewTransaction] as the preview and candidates send it.
Map<String, dynamic> previewTransactionJson(PreviewTransaction tx) => {
  'id': tx.id,
  'booked_date': _day(tx.bookedDate),
  'amount_minor': tx.amountMinor,
  'currency': tx.currency,
  'merchant': null,
  'description_clean': tx.label,
  'account_id': tx.accountId,
};

/// A [PreviewOutcome] as `POST /recurring/preview` sends it.
Map<String, dynamic> previewJson(PreviewOutcome outcome) => switch (outcome) {
  AlreadyInSeries(:final series, :final addable) => {
    'series': seriesJson(series),
    'addable_transactions': [
      for (final tx in addable) previewTransactionJson(tx),
    ],
    'preview': null,
  },
  Proposal(:final preview) => {
    'series': null,
    'preview': {
      'confidence': preview.confidence.name,
      'reasons': [for (final reason in preview.reasons) reason.wireValue],
      'cadence': preview.cadence.wireValue,
      'label': preview.label,
      'expected_amount_minor': preview.expectedAmountMinor,
      'currency': preview.currency,
      'account_id': preview.accountId,
      'transactions': [
        for (final tx in preview.transactions) previewTransactionJson(tx),
      ],
    },
  },
};

/// A [CandidatePage] as `GET /recurring/{id}/candidates` sends it.
Map<String, dynamic> candidatePageJson(CandidatePage page) => {
  'items': [for (final tx in page.items) previewTransactionJson(tx)],
  'page': page.page,
  'page_size': page.pageSize,
  'total': page.total,
};

/// The `/recurring` endpoints over in-memory series: a status change, an
/// archive or a merge changes what the next read returns. The series detail
/// is [details] for its id, or the series with no charge.
class RecurringApi {
  RecurringApi(
    this.api, {
    List<RecurringSeries> series = const [],
    List<RecurringSeries> archived = const [],
    RecurringSummary? summary,
    List<MergeSuggestion> mergeSuggestions = const [],
    Map<String, SeriesDetail> details = const {},
    List<SeriesAccount> accounts = const [],
    List<AppCategory> categories = const [],
    bool failLoad = false,
  }) : series = [
         for (final s in series) seriesJson(s),
         for (final s in archived) {...seriesJson(s), 'archived': true},
       ],
       suggestions = [
         for (final suggestion in mergeSuggestions)
           {
             'target': seriesJson(suggestion.target),
             'source': seriesJson(suggestion.source),
           },
       ] {
    api.on('GET', '/recurring', (call) {
      if (failLoad) {
        throw const ApiFailure(code: 'INTERNAL_ERROR', message: 'boom');
      }
      final archivedOnly = call.query?['archived'] == 'true';
      return [
        for (final s in this.series)
          if ((s['archived'] == true) == archivedOnly) s,
      ];
    });
    api.on(
      'GET',
      '/recurring/:id',
      (call) => details[call.params['id']] != null
          ? seriesDetailJson(details[call.params['id']]!)
          : {..._find(call.params['id']!), 'occurrences': <Object>[]},
    );
    // After `/recurring/:id`: a later route wins, and these are no ids.
    api.reply(
      'GET',
      '/recurring/summary',
      recurringSummaryJson(summary ?? testSummary(activeCount: 0)),
    );
    api.on('GET', '/recurring/merge-suggestions', (_) => suggestions);
    api.on('POST', '/recurring/:id/merge', (call) {
      final sourceId = call.json['source_id'];
      this.series.removeWhere((s) => s['id'] == sourceId);
      suggestions.removeWhere(
        (pair) => (pair['source'] as Map<String, dynamic>)['id'] == sourceId,
      );
      return _find(call.params['id']!);
    });
    api.on('POST', '/recurring/merge-suggestions/dismiss', (call) {
      suggestions.removeWhere(
        (pair) =>
            (pair['source'] as Map<String, dynamic>)['id'] ==
            call.json['source_id'],
      );
      return null;
    });
    api.reply('POST', '/recurring/detect', {
      'created_count': 0,
      'updated_count': 0,
    });
    api.on('POST', '/recurring', (call) {
      final created = {
        ...seriesJson(testSeries(id: 'new-${this.series.length + 1}')),
        'label': call.json['label'],
        'account_id': call.json['account_id'],
        'expected_amount_minor': call.json['expected_amount_minor'],
        'cadence': call.json['cadence'],
        'category_id': call.json['category_id'],
        'is_manual': true,
      };
      this.series.add(created);
      return created;
    });
    api.on('PATCH', '/recurring/:id', (call) {
      return _find(call.params['id']!)..addAll(call.json);
    });
    api.on('POST', '/recurring/:id/archive', (call) {
      return _find(call.params['id']!)..['archived'] = true;
    });
    api.on('POST', '/recurring/:id/unarchive', (call) {
      return _find(call.params['id']!)..['archived'] = false;
    });
    // A series the preview named may not be in the list read so far.
    api.on('POST', '/recurring/:id/occurrences', (call) {
      final id = call.params['id']!;
      return this.series.where((s) => s['id'] == id).firstOrNull ??
          seriesJson(testSeries(id: id));
    });
    api.on('DELETE', '/recurring/:id', (call) {
      this.series.removeWhere((s) => s['id'] == call.params['id']);
      return null;
    });
    api.reply('GET', '/accounts', [
      for (final account in accounts)
        {
          'id': account.id,
          'name': account.name,
          'institution': account.institution,
          'currency': account.currency,
        },
    ]);
    api.reply('GET', '/categories', [
      for (final category in categories) categoryJson(category),
    ]);
  }

  final FakeApi api;
  final List<Map<String, dynamic>> series;
  final List<Map<String, dynamic>> suggestions;

  Map<String, dynamic> _find(String id) =>
      series.firstWhere((s) => s['id'] == id);

  List<(String, Map<String, dynamic>)> _bodies(String method, String path) => [
    for (final call in api.callsTo(method, path))
      (call.params['id']!, call.body == null ? const {} : call.json),
  ];

  List<String> _ids(String method, String path) => [
    for (final call in api.callsTo(method, path)) call.params['id']!,
  ];

  List<(String, Map<String, dynamic>)> get patched =>
      _bodies('PATCH', '/recurring/:id');

  List<Map<String, dynamic>> get created => [
    for (final call in api.callsTo('POST', '/recurring')) call.json,
  ];

  List<(String, Map<String, dynamic>)> get merged =>
      _bodies('POST', '/recurring/:id/merge');

  List<Map<String, dynamic>> get keptApart => [
    for (final call in api.callsTo(
      'POST',
      '/recurring/merge-suggestions/dismiss',
    ))
      call.json,
  ];

  List<(String, Map<String, dynamic>)> get attached =>
      _bodies('POST', '/recurring/:id/occurrences');

  List<String> get archivedIds => _ids('POST', '/recurring/:id/archive');

  List<String> get unarchivedIds => _ids('POST', '/recurring/:id/unarchive');
}
