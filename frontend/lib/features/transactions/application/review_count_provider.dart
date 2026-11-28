import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/transactions_repository.dart';
import 'transactions_controller.dart';

/// How many transactions wait in the review queue: the count the sidebar shows
/// beside « Transactions » (`docs/design/00-design-system.md` §5).
///
/// Read as the `total` of the queue's first page, so it costs one small
/// request. Rows imported or relabelled move the queue.
final reviewCountProvider = FutureProvider<int>((ref) async {
  ref.reloadOn(const {DataChange.ledger, DataChange.labels});
  ref.watch(transactionEditsProvider);
  final page = await ref
      .read(transactionsRepositoryProvider)
      .list(needsReview: true);
  return page.total;
});
