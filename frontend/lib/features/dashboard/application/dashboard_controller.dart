import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../transactions/application/transactions_controller.dart';
import '../data/dashboard_repository.dart';
import '../domain/dashboard_summary.dart';
import '../domain/dashboard_trends.dart';

/// The selected month alongside the summary and the savings series loaded for it.
///
/// The month is always the first of that month. [trends] ends on it, so paging the picker
/// back moves the savings chart's window with it.
@immutable
class DashboardState {
  const DashboardState({
    required this.month,
    required this.summary,
    required this.trends,
    required this.hasTransactions,
  });

  final DateTime month;
  final DashboardSummary summary;
  final DashboardTrends trends;

  /// Whether the user has any transaction at all. Without one the panel shows
  /// its empty state; a month without data still draws the panel with « — ».
  /// Not keyed to [month], though every load re-reads it.
  final bool hasTransactions;
}

/// Holds the selected month and its load state; the backend builds the month view.
///
/// Each load is one `/dashboard/month` request. Without a month (the first load, or a reload
/// before any month has loaded) the backend picks the one to open on, so no clock and no money
/// arithmetic live here.
class DashboardController extends AsyncNotifier<DashboardState> {
  @override
  Future<DashboardState> build() {
    ref.reloadOn(
      const {DataChange.ledger, DataChange.labels, DataChange.preferences},
      refresh: (change) => change == DataChange.ledger
          // New rows can be the first ones, or a later month: start over.
          ? ref.invalidateSelf()
          // Same months, new figures: stay on the month on display.
          : unawaited(reloadSummary()),
    );
    return _fetch(null);
  }

  Future<void> changeMonth(DateTime month) => _load(month);

  /// Re-reads the month on display, after something it carries changed elsewhere (the
  /// savings-rate goal, in Préférences).
  Future<void> reloadSummary() => _load(state.value?.month);

  Future<void> refresh() => _load(state.value?.month);

  Future<void> _load(DateTime? month) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetch(month));
  }

  Future<DashboardState> _fetch(DateTime? month) async {
    final view = await ref.read(dashboardRepositoryProvider).month(month);
    return DashboardState(
      month: view.month,
      summary: view.summary,
      trends: view.trends,
      hasTransactions: view.hasData,
    );
  }
}

final dashboardControllerProvider =
    AsyncNotifierProvider<DashboardController, DashboardState>(
      DashboardController.new,
    );

/// Points the transactions list at what a « Dépenses par catégorie » row
/// stands for: [categoryId] over the whole of [month]. The « Autres » fold has
/// no single category, so it clears the category and keeps the month.
void focusTransactionsOnCategory(
  TransactionFiltersNotifier filters, {
  required String? categoryId,
  required DateTime month,
}) {
  filters
    ..clearImport()
    ..setCategory(categoryId)
    ..setDateRange(
      DateTime(month.year, month.month),
      DateTime(month.year, month.month + 1, 0),
    );
}
