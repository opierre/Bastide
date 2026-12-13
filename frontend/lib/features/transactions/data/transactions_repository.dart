import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_client_provider.dart';
import '../../../core/api/wire_dates.dart';
import '../domain/transaction.dart';
import '../../../core/logos/logo_ref.dart';

/// Calls the `/transactions` endpoints and maps the wire JSON to domain
/// models. The category picker reads the shared catalog
/// (`categoriesControllerProvider`), never `/categories` from here.
class TransactionsRepository {
  TransactionsRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<TransactionsPage> list({
    String? accountId,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? categoryId,
    bool? needsReview,
    String? importBatchId,
    String? seriesId,
    String? q,
    int page = 1,
    bool includeLinkedCards = false,
    int? limit,
  }) async {
    final query = <String, String>{
      'page': '$page',
      // Page size; the backend's default when absent.
      if (limit != null) 'limit': '$limit',
      'account_id': ?accountId,
      // Widens the account filter to the deferred cards settled on it.
      if (includeLinkedCards) 'include_linked_cards': 'true',
      if (dateFrom != null) 'from': formatWireDate(dateFrom),
      if (dateTo != null) 'to': formatWireDate(dateTo),
      'category_id': ?categoryId,
      if (needsReview != null) 'needs_review': '$needsReview',
      'import_batch_id': ?importBatchId,
      'series_id': ?seriesId,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
    };
    final json =
        await _apiClient.get('/transactions', query: query)
            as Map<String, dynamic>;
    return TransactionsPage(
      items: (json['items'] as List<dynamic>)
          .map((entry) => _parse(entry as Map<String, dynamic>))
          .toList(),
      page: json['page'] as int,
      pageSize: json['page_size'] as int,
      total: json['total'] as int,
      netMinor: json['net_minor'] as int?,
    );
  }

  /// One transaction by [id]; an unknown id fails with `ApiFailure`.
  Future<Transaction> get(String id) async {
    final json = await _apiClient.get('/transactions/$id');
    return _parse(json as Map<String, dynamic>);
  }

  Future<Transaction> update(
    String id, {
    String? categoryId,
    String? descriptionClean,
    String? merchant,
  }) async {
    final json = await _apiClient.patch(
      '/transactions/$id',
      body: {
        'category_id': ?categoryId,
        'description_clean': ?descriptionClean,
        'merchant': ?merchant,
      },
    );
    return _parse(json as Map<String, dynamic>);
  }

  /// What the inspector shows around transaction [id]: its import, the rule
  /// that filed it, its series and the merchant's earlier operations.
  Future<TransactionContext> context(String id) async {
    final json =
        await _apiClient.get('/transactions/$id/context')
            as Map<String, dynamic>;
    final rule = json['rule'] as Map<String, dynamic>?;
    final series = json['series'] as Map<String, dynamic>?;
    return TransactionContext(
      importBatchId: json['import_batch_id'] as String,
      importFileName: json['import_file_name'] as String?,
      rule: rule == null
          ? null
          : TransactionRuleRef(
              id: rule['id'] as String,
              pattern: rule['pattern'] as String,
            ),
      series: series == null
          ? null
          : TransactionSeriesRef(
              id: series['id'] as String,
              cadence: series['cadence'] as String,
              nextExpectedDate: DateTime.parse(
                series['next_expected_date'] as String,
              ),
            ),
      sameMerchant: [
        for (final entry
            in (json['same_merchant'] as List<dynamic>)
                .cast<Map<String, dynamic>>())
          SameMerchantOperation(
            id: entry['id'] as String,
            bookedDate: DateTime.parse(entry['booked_date'] as String),
            amountMinor: entry['amount_minor'] as int,
            currency: entry['currency'] as String,
          ),
      ],
    );
  }

  Transaction _parse(Map<String, dynamic> json) {
    final categoryJson = json['category'] as Map<String, dynamic>?;
    return Transaction(
      id: json['id'] as String,
      accountId: json['account_id'] as String,
      bookedDate: DateTime.parse(json['booked_date'] as String),
      valueDate: json['value_date'] == null
          ? null
          : DateTime.parse(json['value_date'] as String),
      amountMinor: json['amount_minor'] as int,
      currency: json['currency'] as String,
      descriptionRaw: json['description_raw'] as String,
      descriptionClean: json['description_clean'] as String,
      memo: json['memo'] as String?,
      merchant: json['merchant'] as String?,
      category: categoryJson == null
          ? null
          : TransactionCategory(
              id: categoryJson['id'] as String,
              name: categoryJson['name'] as String,
              kind: categoryJson['kind'] as String,
              icon: categoryJson['icon'] as String,
              color: categoryJson['color'] as String,
            ),
      categorizationSource: CategorizationSource.fromWire(
        json['categorization_source'] as String,
      ),
      categorizationConfidence: (json['categorization_confidence'] as num?)
          ?.toDouble(),
      needsReview: json['needs_review'] as bool,
      fitid: json['fitid'] as String?,
      dedupHash: json['dedup_hash'] as String,
      recurringSeriesId: json['recurring_series_id'] as String?,
      logo: LogoRef.fromJson(json),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

final transactionsRepositoryProvider = Provider<TransactionsRepository>((ref) {
  return TransactionsRepository(ref.watch(apiClientProvider));
});
