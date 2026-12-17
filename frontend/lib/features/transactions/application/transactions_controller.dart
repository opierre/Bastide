import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../categories/categories.dart';
import '../data/transactions_repository.dart';
import '../domain/transaction.dart';
import 'review_count_provider.dart';

/// Whether [filters] widen their account to the deferred cards settled on it.
///
/// An account filter takes in those cards, so the panel lists what the account
/// detail lists (its « Voir tout » lands here). A card picked in the filter has
/// no cards of its own and reads alone. The settlement debit is filed as a
/// transfer, so the card's monthly debit and the purchases it pays are never
/// both counted as spending.
///
/// The « À vérifier » tab reads none of the list's filters (see
/// [TransactionFilters.isReviewTab]), so it never widens anything.
bool takesInLinkedCards(TransactionFilters filters) =>
    !filters.isReviewTab && filters.accountId != null;

/// An import narrowing the list to the operations it added. Carries the
/// import's file name so the filter row can name it without loading the
/// import history.
@immutable
class ImportBatchFilter {
  const ImportBatchFilter({required this.id, required this.fileName});

  final String id;
  final String fileName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ImportBatchFilter &&
          other.id == id &&
          other.fileName == fileName);

  @override
  int get hashCode => Object.hash(id, fileName);
}

/// The active list filters, held separately from the loaded page so a filter
/// change is a single state transition the controller can watch and react to
/// — see [TransactionsController.build].
@immutable
class TransactionFilters {
  const TransactionFilters({
    this.accountId,
    this.dateFrom,
    this.dateTo,
    this.categoryId,
    this.needsReview,
    this.importBatch,
    this.operationId,
    this.q = '',
    this.page = 1,
  });

  final String? accountId;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final String? categoryId;

  /// `true` is the « À vérifier » tab; `null`/`false` is « Toutes ».
  final bool? needsReview;

  /// Set from an import history row; shown as a removable chip.
  final ImportBatchFilter? importBatch;

  /// Set from a deep link (an account's « Opérations » row): the list holds that one operation and nothing else.
  /// Shown as a removable chip; any other filter lifts it.
  final String? operationId;
  final String q;
  final int page;

  /// The « À vérifier » tab: the whole review queue, searched by [q] only.
  ///
  /// Its count is the one on the tab and in the sidebar, so the account,
  /// period and category picked on « Toutes » (whose filter row this tab does
  /// not show) must not narrow it unseen. They are kept, and apply again on
  /// the way back.
  bool get isReviewTab => needsReview == true;

  /// Whether « Toutes » is narrowed by anything the filter row or the search
  /// field set: what tells « no transaction at all » from « none of these ».
  bool get hasListFilter =>
      accountId != null ||
      dateFrom != null ||
      dateTo != null ||
      categoryId != null ||
      importBatch != null ||
      operationId != null ||
      q.trim().isNotEmpty;

  /// Library-private: other features move the filters through the named
  /// intents of [TransactionFiltersNotifier], never by composing changes.
  TransactionFilters _copyWith({
    String? accountId,
    bool clearAccountId = false,
    DateTime? dateFrom,
    DateTime? dateTo,
    bool clearDateRange = false,
    String? categoryId,
    bool clearCategoryId = false,
    bool? needsReview,
    bool clearNeedsReview = false,
    ImportBatchFilter? importBatch,
    bool clearImportBatch = false,
    bool clearOperation = false,
    String? q,
    int? page,
  }) {
    return TransactionFilters(
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      dateFrom: clearDateRange ? null : (dateFrom ?? this.dateFrom),
      dateTo: clearDateRange ? null : (dateTo ?? this.dateTo),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      needsReview: clearNeedsReview ? null : (needsReview ?? this.needsReview),
      importBatch: clearImportBatch ? null : (importBatch ?? this.importBatch),
      operationId: clearOperation ? null : operationId,
      q: q ?? this.q,
      page: page ?? this.page,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionFilters &&
          other.accountId == accountId &&
          other.dateFrom == dateFrom &&
          other.dateTo == dateTo &&
          other.categoryId == categoryId &&
          other.needsReview == needsReview &&
          other.importBatch == importBatch &&
          other.operationId == operationId &&
          other.q == q &&
          other.page == page);

  @override
  int get hashCode => Object.hash(
    accountId,
    dateFrom,
    dateTo,
    categoryId,
    needsReview,
    importBatch,
    operationId,
    q,
    page,
  );
}

class TransactionFiltersNotifier extends Notifier<TransactionFilters> {
  @override
  TransactionFilters build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    return const TransactionFilters();
  }

  /// An import belongs to one account, so moving to another account drops
  /// the import filter rather than leaving a list that can only be empty.
  void setAccount(String? accountId) => state = state._copyWith(
    accountId: accountId,
    clearAccountId: accountId == null,
    clearImportBatch: accountId != state.accountId,
    clearOperation: true,
    page: 1,
  );

  void setDateRange(DateTime? from, DateTime? to) => state = state._copyWith(
    dateFrom: from,
    dateTo: to,
    clearDateRange: from == null && to == null,
    clearOperation: true,
    page: 1,
  );

  void setCategory(String? categoryId) => state = state._copyWith(
    categoryId: categoryId,
    clearCategoryId: categoryId == null,
    clearOperation: true,
    page: 1,
  );

  void setNeedsReview(bool? value) => state = state._copyWith(
    needsReview: value,
    clearNeedsReview: value == null,
    page: 1,
  );

  /// Narrows the list to exactly what [batch] added, in [accountId]. Every
  /// other filter is dropped: a leftover period, category or search would
  /// hide some of the import's operations.
  void showImport(ImportBatchFilter batch, {required String accountId}) =>
      state = TransactionFilters(accountId: accountId, importBatch: batch);

  /// Opens « Toutes » on [accountId], from that account's « Voir tout ». An
  /// import filter or a deep-linked operation is dropped; the period, the
  /// category and the search stay. « À vérifier » would hide the account
  /// filter, so the tab switches.
  void showAccount(String accountId) => state = state._copyWith(
    accountId: accountId,
    clearNeedsReview: true,
    clearImportBatch: true,
    clearOperation: true,
    page: 1,
  );

  /// Opens « Toutes » on what a « Dépenses par catégorie » row stands for:
  /// [categoryId] over the whole of [month]. The « Autres » fold has no single
  /// category, so a null [categoryId] lifts the category and keeps the month.
  /// An import filter or a deep-linked operation is dropped, and « À vérifier »,
  /// which would hide the filters, gives way to « Toutes ».
  void focusCategoryMonth(String? categoryId, DateTime month) =>
      state = state._copyWith(
        categoryId: categoryId,
        clearCategoryId: categoryId == null,
        dateFrom: DateTime(month.year, month.month),
        dateTo: DateTime(month.year, month.month + 1, 0),
        clearNeedsReview: true,
        clearImportBatch: true,
        clearOperation: true,
        page: 1,
      );

  void clearImport() =>
      state = state._copyWith(clearImportBatch: true, page: 1);

  /// « Effacer les filtres »: lifts every filter of « Toutes » and the search,
  /// staying on the tab.
  void clearFilters() =>
      state = TransactionFilters(needsReview: state.needsReview);

  /// Narrows the list to operation [id] alone, from a deep link. Every other
  /// filter is dropped, so nothing hides it and nothing shows beside it.
  void showOperation(String id) => state = TransactionFilters(operationId: id);

  void clearOperation() =>
      state = state._copyWith(clearOperation: true, page: 1);

  void setQuery(String q) =>
      state = state._copyWith(q: q, clearOperation: true, page: 1);

  void setPage(int page) => state = state._copyWith(page: page);
}

final transactionFiltersProvider =
    NotifierProvider<TransactionFiltersNotifier, TransactionFilters>(
      TransactionFiltersNotifier.new,
    );

/// The filtered, paginated transaction list. Rebuilds from the API whenever
/// [transactionFiltersProvider] changes — the filter bar and pager only ever
/// touch that provider, never this one directly.
class TransactionsController extends AsyncNotifier<TransactionsPage> {
  @override
  Future<TransactionsPage> build() {
    // Quietly: blanking the rows the user is reading into a skeleton to
    // restate a category is worse than the stale chip it replaces.
    ref.reloadOn(
      const {DataChange.ledger, DataChange.labels},
      refresh: (_) {
        if (!_reporting) unawaited(refreshQuietly());
      },
    );
    final filters = ref.watch(transactionFiltersProvider);
    return _fetch(filters);
  }

  Future<TransactionsPage> _fetch(TransactionFilters filters) {
    final repository = ref.read(transactionsRepositoryProvider);
    if (filters.isReviewTab) {
      return repository.list(
        needsReview: true,
        q: filters.q,
        page: filters.page,
      );
    }
    if (filters.operationId case final id?) {
      return repository
          .get(id)
          .then(
            (transaction) => TransactionsPage(
              items: [transaction],
              page: 1,
              pageSize: 1,
              total: 1,
              netMinor: transaction.amountMinor,
            ),
          );
    }
    return ref
        .read(transactionsRepositoryProvider)
        .list(
          accountId: filters.accountId,
          includeLinkedCards: takesInLinkedCards(filters),
          dateFrom: filters.dateFrom,
          dateTo: filters.dateTo,
          categoryId: filters.categoryId,
          needsReview: filters.needsReview,
          importBatchId: filters.importBatch?.id,
          q: filters.q,
          page: filters.page,
        );
  }

  Future<void> refresh() async {
    final filters = ref.read(transactionFiltersProvider);
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetch(filters));
  }

  /// Re-reads the current page without dropping to a loading state.
  ///
  /// What a categorization run needs: it commits a batch every couple of
  /// seconds, and rows leave the review queue as it does. Going through
  /// [refresh] would blank the list into a skeleton on every progress update, which is
  /// the opposite of the calm, non-blocking progress the panel promises — and
  /// a failed background refresh leaves the rows already on screen rather than
  /// replacing them with an error.
  Future<void> refreshQuietly() async {
    final filters = ref.read(transactionFiltersProvider);
    try {
      state = AsyncValue.data(await _fetch(filters));
    } catch (_) {
      // Deliberately swallowed: nobody asked for this refresh.
    }
  }

  /// Whether this controller is reporting its own edit, which it has already
  /// patched into the page: re-reading the page for it would drop a row just
  /// confirmed in « À vérifier » from under the user.
  bool _reporting = false;

  /// Patches [transaction]'s category. Sets `source=user` server-side and
  /// clears `needs_review` — see the ai-categorization skill.
  Future<void> updateCategory(
    Transaction transaction,
    String categoryId,
  ) async {
    final updated = await ref
        .read(transactionsRepositoryProvider)
        .update(transaction.id, categoryId: categoryId);
    _replace(updated);
    _reporting = true;
    try {
      ref.reportChange(DataChange.labels);
    } finally {
      _reporting = false;
    }
    // The queue tab has no pager: once its page is filed, the rows still
    // waiting come up in its place.
    if (state.value case TransactionsPage(
      items: [],
      total: > 0,
    ) when ref.read(transactionFiltersProvider).isReviewTab) {
      await refreshQuietly();
    }
  }

  /// Accepts the model's proposal for [transaction] as-is.
  ///
  /// The same patch a correction makes, and deliberately so: a confirmed guess
  /// becomes `source = user`, because the user has now said it — the run that
  /// guessed it is no longer what the row rests on, and a later run must never
  /// reconsider it.
  Future<void> confirmProposal(Transaction transaction) async {
    final proposed = transaction.category;
    if (proposed == null) return;
    await updateCategory(transaction, proposed.id);
  }

  /// Puts [updated] in place of its row, except on the « À vérifier » tab
  /// once the row is filed: there it leaves the page and the page's total,
  /// so the queue and its progress agree with the tab's count without waiting
  /// for a reload.
  void _replace(Transaction updated) {
    final current = state.value;
    if (current == null) return;
    final leavesQueue =
        ref.read(transactionFiltersProvider).isReviewTab &&
        !updated.needsReview &&
        current.items.any((transaction) => transaction.id == updated.id);
    state = AsyncValue.data(
      TransactionsPage(
        items: [
          for (final transaction in current.items)
            if (transaction.id != updated.id)
              transaction
            else if (!leavesQueue)
              updated,
        ],
        page: current.page,
        pageSize: current.pageSize,
        total: leavesQueue ? current.total - 1 : current.total,
        netMinor: current.netMinor,
      ),
    );
  }
}

final transactionsControllerProvider =
    AsyncNotifierProvider<TransactionsController, TransactionsPage>(
      TransactionsController.new,
    );

/// Whether the user has no transaction at all: nothing on « Toutes » with no
/// filter or search narrowing it, and nothing waiting in the review queue.
/// The panel then shows its empty state alone, without tabs or filters, and
/// sends the user to the imports. False while the page loads or failed.
///
/// Disposed with the panel: kept alive, it would rebuild mid-frame when the
/// next session's sidebar first reads the review count.
final transactionsHaveNoneProvider = Provider.autoDispose<bool>((ref) {
  final filters = ref.watch(transactionFiltersProvider);
  final reviewCount = ref.watch(reviewCountProvider).value ?? 0;
  return switch (ref.watch(transactionsControllerProvider)) {
    AsyncData(:final value) =>
      value.total == 0 &&
          !filters.isReviewTab &&
          !filters.hasListFilter &&
          reviewCount == 0,
    _ => false,
  };
});

/// The categories the list's category filter offers: main categories only.
/// Picking one also matches its sub-categories (the API widens the filter), so
/// listing them too would only make the menu long and hard to scan.
///
/// Disposed with the panel, like [transactionsHaveNoneProvider].
final transactionFilterCategoriesProvider =
    Provider.autoDispose<List<AppCategory>>((ref) {
      final categories =
          ref.watch(categoriesControllerProvider).value ??
          const <AppCategory>[];
      return [
        for (final category in categories)
          if (category.parentId == null) category,
      ];
    });
