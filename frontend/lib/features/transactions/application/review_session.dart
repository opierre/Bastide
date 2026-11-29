import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/transaction.dart';
import 'transactions_controller.dart';

/// One sitting on the « À vérifier » tab: the queue on screen, how much of
/// it has been filed, and the rows whose Confirmer is in flight.
@immutable
class ReviewSessionState {
  const ReviewSessionState({
    this.items = const [],
    this.remaining = 0,
    this.baseline = 0,
    this.confirming = const {},
  });

  /// The queue's rows on screen.
  final List<Transaction> items;

  /// How many rows still wait for review, as the API counts them.
  final int remaining;

  /// The largest queue seen this session. The API only reports what is
  /// still unreviewed, so the progress counts against this: it grows when an
  /// import or a run adds rows, and never shrinks, because a filed row is
  /// progress, not a smaller job.
  final int baseline;

  /// The ids of the rows whose Confirmer has not landed yet.
  final Set<String> confirming;

  /// How many rows were filed this session.
  int get done => math.max(0, baseline - remaining);

  /// The share filed: full when there was nothing to review.
  double get fraction => baseline == 0 ? 1.0 : done / baseline;

  /// How many rows on screen carry a proposal from the model.
  int get proposedCount =>
      items.where((transaction) => transaction.hasModelProposal).length;

  bool isConfirming(String transactionId) => confirming.contains(transactionId);

  ReviewSessionState _copyWith({
    List<Transaction>? items,
    int? remaining,
    int? baseline,
    Set<String>? confirming,
  }) => ReviewSessionState(
    items: items ?? this.items,
    remaining: remaining ?? this.remaining,
    baseline: baseline ?? this.baseline,
    confirming: confirming ?? this.confirming,
  );
}

/// The review session, kept while the queue is on screen.
///
/// It follows the queue's page: a row filed from it leaves the page and its
/// total ([TransactionsController.updateCategory]), so the progress moves at
/// once. A change of the filters (leaving the tab, searching it, paging it)
/// starts a new session, as does leaving the panel.
class ReviewSession extends Notifier<ReviewSessionState> {
  @override
  ReviewSessionState build() {
    ref.watch(transactionFiltersProvider);
    ref.listen(transactionsControllerProvider, (_, next) {
      if (next case AsyncData(:final value)) {
        state = _seen(state, value);
      }
    });
    return switch (ref.read(transactionsControllerProvider)) {
      AsyncData(:final value) => _seen(const ReviewSessionState(), value),
      _ => const ReviewSessionState(),
    };
  }

  static ReviewSessionState _seen(
    ReviewSessionState session,
    TransactionsPage page,
  ) => session._copyWith(
    items: page.items,
    remaining: page.total,
    baseline: math.max(session.baseline, page.total),
  );

  /// Accepts the model's proposal for [transaction]; once it lands the row
  /// leaves the queue. A second press while the first is in flight does
  /// nothing. Throws what the patch threw, for the caller to show; the row
  /// then stays, its button idle again.
  Future<void> confirm(Transaction transaction) async {
    final id = transaction.id;
    if (state.isConfirming(id)) return;
    state = state._copyWith(confirming: {...state.confirming, id});
    try {
      await ref
          .read(transactionsControllerProvider.notifier)
          .confirmProposal(transaction);
    } finally {
      if (ref.mounted) {
        state = state._copyWith(confirming: {...state.confirming}..remove(id));
      }
    }
  }
}

final reviewSessionProvider =
    NotifierProvider.autoDispose<ReviewSession, ReviewSessionState>(
      ReviewSession.new,
    );
