import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';

import 'fake_api.dart';

String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);

/// A [Transaction] as `GET /transactions` sends it.
Map<String, dynamic> transactionJson(Transaction tx) => {
  'id': tx.id,
  'account_id': tx.accountId,
  'booked_date': _day(tx.bookedDate),
  'value_date': _day(tx.valueDate),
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
