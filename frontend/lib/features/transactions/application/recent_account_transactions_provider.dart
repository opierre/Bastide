import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/transactions_repository.dart';
import '../domain/transaction.dart';

/// How many of an account's latest transactions the account detail lists.
const recentTransactionCount = 8;

/// An account's latest transactions, newest first, its linked cards' purchases
/// among them — card spending is paid from this account, so the list reads
/// incomplete without it. Re-read when rows are imported or relabelled.
///
/// Both a card's monthly settlement debit and the purchases it pays show here;
/// the settlement rule files the debit as a transfer, and the account page's
/// figures (balance, period stats) stay the account's own ledger, so nothing is
/// summed twice.
final recentAccountTransactionsProvider = FutureProvider.autoDispose
    .family<List<Transaction>, String>((ref, accountId) async {
      ref.reloadOn(const {DataChange.ledger, DataChange.labels});
      final page = await ref
          .read(transactionsRepositoryProvider)
          .list(
            accountId: accountId,
            includeLinkedCards: true,
            limit: recentTransactionCount,
          );
      return page.items;
    });

/// A recurring series' charges, newest first, for the series detail. Re-read
/// when rows are imported or relabelled (a charge added to the series is a
/// relabel).
///
/// shortcut: one page of the API's largest size, 200 charges (16 years of a
/// monthly series); page through if a series ever outgrows it.
final seriesTransactionsProvider = FutureProvider.autoDispose
    .family<List<Transaction>, String>((ref, seriesId) async {
      ref.reloadOn(const {DataChange.ledger, DataChange.labels});
      final page = await ref
          .read(transactionsRepositoryProvider)
          .list(seriesId: seriesId, limit: 200);
      return page.items;
    });
