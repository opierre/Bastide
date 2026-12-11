import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';

import 'fake_api.dart';

/// A [Transaction] as `GET /transactions` sends it.
Map<String, dynamic> transactionJson(Transaction tx) => {
  'id': tx.id,
  'account_id': tx.accountId,
  'booked_date': wireDay(tx.bookedDate),
  'value_date': wireDay(tx.valueDate),
  'amount_minor': tx.amountMinor,
  'currency': tx.currency,
  'description_raw': tx.descriptionRaw,
  'description_clean': tx.descriptionClean,
  'memo': tx.memo,
  'merchant': tx.merchant,
  'category': tx.category == null
      ? null
      : {
          'id': tx.category!.id,
          'name': tx.category!.name,
          'kind': tx.category!.kind,
          'icon': tx.category!.icon,
          'color': tx.category!.color,
        },
  'categorization_source': tx.categorizationSource.wireValue,
  'categorization_confidence': tx.categorizationConfidence,
  'needs_review': tx.needsReview,
  'fitid': tx.fitid,
  'dedup_hash': tx.dedupHash,
  'recurring_series_id': tx.recurringSeriesId,
  'logo_rule_id': tx.logo?.ruleId,
  'logo_updated_at': tx.logo?.updatedAt.toIso8601String(),
  'created_at': tx.createdAt.toIso8601String(),
  'updated_at': tx.updatedAt.toIso8601String(),
};

/// One page of `GET /transactions`.
Map<String, dynamic> transactionsPageJson(
  List<Transaction> items, {
  int page = 1,
  int pageSize = 50,
  int? total,
  int? netMinor,
}) => {
  'items': [for (final tx in items) transactionJson(tx)],
  'page': page,
  'page_size': pageSize,
  'total': total ?? items.length,
  'net_minor':
      netMinor ?? items.fold<int>(0, (sum, tx) => sum + tx.amountMinor),
};

/// An [AppCategory] as `GET /categories` sends it.
Map<String, dynamic> categoryJson(AppCategory category) => {
  'id': category.id,
  'user_id': category.userId,
  'parent_id': category.parentId,
  'name': category.name,
  'kind': category.kind,
  'icon': category.icon,
  'color': category.color,
  'is_system': category.isSystem,
};

/// Serves `GET /transactions` from [items], and `GET /categories`.
void serveTransactions(
  FakeApi api,
  List<Transaction> items, {
  List<AppCategory> categories = const [],
}) {
  api.on('GET', '/transactions', (_) => transactionsPageJson(items));
  api.reply('GET', '/categories', [
    for (final category in categories) categoryJson(category),
  ]);
}

/// A [TransactionContext] as `GET /transactions/{id}/context` sends it.
Map<String, dynamic> contextJson(TransactionContext context) => {
  'import_batch_id': context.importBatchId,
  'import_file_name': context.importFileName,
  'rule': context.rule == null
      ? null
      : {'id': context.rule!.id, 'pattern': context.rule!.pattern},
  'series': context.series == null
      ? null
      : {
          'id': context.series!.id,
          'cadence': context.series!.cadence,
          'next_expected_date': wireDay(context.series!.nextExpectedDate),
        },
  'same_merchant': [
    for (final op in context.sameMerchant)
      {
        'id': op.id,
        'booked_date': wireDay(op.bookedDate),
        'amount_minor': op.amountMinor,
        'currency': op.currency,
      },
  ],
};

/// The `/transactions` endpoints over an in-memory ledger, with the category
/// catalog, the review count and the inspector's context.
///
/// `GET /transactions?needs_review=true` answers the rows that need review,
/// with [reviewTotal] as their total when given. Pages hold 50 rows, as the
/// backend's default page size. Refiling a row through
/// `PATCH /transactions/{id}` files it by hand, as the backend does.
class TransactionsApi {
  TransactionsApi(
    this.api, {
    List<Transaction> items = const [],
    this.categories = const [],
    int? reviewTotal,
    int? netMinor,
    TransactionContext? context,
  }) : items = [for (final tx in items) transactionJson(tx)] {
    api.on('GET', '/transactions', (call) {
      final review = call.query?['needs_review'] == 'true';
      final rows = [
        for (final row in this.items)
          if (!review || row['needs_review'] == true) row,
      ];
      final page = int.tryParse(call.query?['page'] ?? '') ?? 1;
      return {
        'items': rows.skip((page - 1) * 50).take(50).toList(),
        'page': page,
        'page_size': 50,
        'total': review ? reviewTotal ?? rows.length : rows.length,
        'net_minor':
            netMinor ??
            rows.fold<int>(0, (sum, row) => sum + (row['amount_minor'] as int)),
      };
    });
    api.on('GET', '/transactions/:id', (call) => _find(call.params['id']!));
    api.on('PATCH', '/transactions/:id', (call) {
      final row = _find(call.params['id']!);
      final categoryId = call.json['category_id'] as String?;
      if (categoryId != null) {
        final category = categories.where((c) => c.id == categoryId);
        if (category.isNotEmpty) {
          row['category'] = {
            'id': category.first.id,
            'name': category.first.name,
            'kind': category.first.kind,
            'icon': category.first.icon,
            'color': category.first.color,
          };
        }
        row
          ..['categorization_source'] = 'user'
          ..['needs_review'] = false;
      }
      return row;
    });
    api.on(
      'GET',
      '/transactions/:id/context',
      (_) => contextJson(
        context ??
            const TransactionContext(
              importBatchId: 'b1',
              importFileName: 'releve.ofx',
              rule: null,
              series: null,
              sameMerchant: [],
            ),
      ),
    );
    api.reply('GET', '/categories', [
      for (final category in categories) categoryJson(category),
    ]);
    api.reply('GET', '/rules/suggestion', {
      'match_field': 'description_clean',
      'match_type': 'contains',
      'pattern': 'ASSUR',
    });
  }

  final FakeApi api;
  final List<AppCategory> categories;

  /// The ledger as the backend holds it, wire-shaped.
  final List<Map<String, dynamic>> items;

  Map<String, dynamic> _find(String id) {
    for (final row in items) {
      if (row['id'] == id) return row;
    }
    throw const ApiFailure(
      code: 'TRANSACTION_NOT_FOUND',
      message: 'Transaction not found',
    );
  }

  /// The `(id, body)` of every `PATCH /transactions/{id}`.
  List<(String, Map<String, dynamic>)> get patched => [
    for (final call in api.callsTo('PATCH', '/transactions/:id'))
      (call.params['id']!, call.json),
  ];
}
