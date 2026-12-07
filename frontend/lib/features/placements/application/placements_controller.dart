import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../../core/clock/clock_provider.dart';
import '../../../core/panels/panel_writes.dart';
import '../../../core/selection/selection.dart' as core;
import '../data/placements_repository.dart';
import '../domain/investment.dart';
import '../domain/placement_timeline.dart';

/// How many stale-value banners the list pane shows before « et {n} autres »
/// (`17-placements.md` §List pane 3).
const staleBannerLimit = 3;

/// Everything the Placements panel's list renders: the placements, the
/// summary line, and the last panel action that failed.
@immutable
class PlacementsState implements PanelState<PlacementsState> {
  const PlacementsState({
    required this.investments,
    required this.summary,
    this.actionError,
  });

  /// Open placements first, closed ones last (the API's order).
  final List<Investment> investments;
  final InvestmentSummary summary;
  @override
  final Object? actionError;

  /// The open placements whose value is older than the stale limit.
  List<Investment> get stale => [
    for (final investment in investments)
      if (investment.valueStale && !investment.isClosed) investment,
  ];

  /// The placement the inspector shows for a selection of [id]: that one
  /// when it exists, else the first of the table.
  Investment? selectedIn(String? id) =>
      core.selectedIn(investments, id, (investment) => investment.id);

  @override
  PlacementsState withActionError(Object? error) => PlacementsState(
    investments: investments,
    summary: summary,
    actionError: error,
  );

  /// The panel has no view flags of its own: the selection is a provider.
  @override
  PlacementsState keepViewFlags(PlacementsState previous) => this;
}

/// The Placements panel's state. Every write reloads: each figure on the
/// panel is derived server-side, so the client never patches one itself.
///
/// Writes issued from a form rethrow, so the form shows the failure where
/// the user can fix it; writes issued from the panel (delete, reopen) land
/// in [PlacementsState.actionError].
class PlacementsController extends AsyncNotifier<PlacementsState>
    with ActionErrors<PlacementsState>, PanelWrites<PlacementsState> {
  PlacementsRepository get _repository =>
      ref.read(placementsRepositoryProvider);

  @override
  Future<PlacementsState> build() {
    ref.reloadOn(const {});
    return _load();
  }

  @override
  Future<PlacementsState> load() => _load();

  /// A placement counts in the net worth at its last declared value.
  @override
  void afterWrite() => ref.reportChange(DataChange.balances);

  Future<PlacementsState> _load() async {
    final (investments, summary) = await (
      _repository.list(),
      _repository.summary(),
    ).wait;
    return PlacementsState(investments: investments, summary: summary);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_load);
  }

  /// Re-reads [id]'s open inspector after a write on it.
  void _detailChanged(String id) => ref.invalidate(placementDetailProvider(id));

  Future<InvestmentDetail> create({
    required String name,
    required String institution,
    required Envelope envelope,
    required DateTime openedOn,
    int? initialPaymentsMinor,
    int? initialValueMinor,
  }) => formWrite(() async {
    final created = await _repository.create(
      name: name,
      institution: institution,
      envelope: envelope,
      openedOn: openedOn,
      initialPaymentsMinor: initialPaymentsMinor,
      initialValueMinor: initialValueMinor,
    );
    ref.read(selectedPlacementProvider.notifier).select(created.investment.id);
    _detailChanged(created.investment.id);
    return created;
  });

  Future<void> updatePlacement(
    String id, {
    required String name,
    required String institution,
    required Envelope envelope,
    required DateTime openedOn,
  }) => formWrite(() async {
    await _repository.update(
      id,
      name: name,
      institution: institution,
      envelope: envelope,
      openedOn: openedOn,
    );
    _detailChanged(id);
  });

  Future<void> close(
    String id, {
    required DateTime closedOn,
    required int finalAmountMinor,
  }) => formWrite(() async {
    await _repository.close(
      id,
      closedOn: closedOn,
      finalAmountMinor: finalAmountMinor,
    );
    _detailChanged(id);
  });

  Future<void> reopen(String id) => panelWrite(() async {
    await _repository.reopen(id);
    _detailChanged(id);
  });

  /// Deletes a placement and its whole history. A failure lands in the
  /// panel's banner; the confirmation closes either way.
  Future<void> delete(String id) => panelWrite(() => _repository.delete(id));

  Future<void> addMovement(
    String id, {
    required DateTime occurredOn,
    required int amountMinor,
    String? note,
    String? transactionId,
  }) => formWrite(() async {
    await _repository.addMovement(
      id,
      occurredOn: occurredOn,
      amountMinor: amountMinor,
      note: note,
      transactionId: transactionId,
    );
    _detailChanged(id);
  });

  Future<void> updateMovement(
    String id,
    String movementId, {
    required DateTime occurredOn,
    required int amountMinor,
    String? note,
    String? transactionId,
  }) => formWrite(() async {
    await _repository.updateMovement(
      id,
      movementId,
      occurredOn: occurredOn,
      amountMinor: amountMinor,
      note: note,
      transactionId: transactionId,
    );
    _detailChanged(id);
  });

  Future<void> deleteMovement(String id, String movementId) =>
      formWrite(() async {
        await _repository.deleteMovement(id, movementId);
        _detailChanged(id);
      });

  Future<void> addValuation(
    String id, {
    required DateTime valuedOn,
    required int valueMinor,
    String? note,
  }) => formWrite(() async {
    await _repository.addValuation(
      id,
      valuedOn: valuedOn,
      valueMinor: valueMinor,
      note: note,
    );
    _detailChanged(id);
  });

  Future<void> updateValuation(
    String id,
    String valuationId, {
    required DateTime valuedOn,
    required int valueMinor,
    String? note,
  }) => formWrite(() async {
    await _repository.updateValuation(
      id,
      valuationId,
      valuedOn: valuedOn,
      valueMinor: valueMinor,
      note: note,
    );
    _detailChanged(id);
  });

  Future<void> deleteValuation(String id, String valuationId) =>
      formWrite(() async {
        await _repository.deleteValuation(id, valuationId);
        _detailChanged(id);
      });
}

final placementsControllerProvider =
    AsyncNotifierProvider<PlacementsController, PlacementsState>(
      PlacementsController.new,
    );

/// One placement with its history, for the inspector. Invalidated by every
/// write on that placement.
final placementDetailProvider = FutureProvider.family<InvestmentDetail, String>(
  (ref, id) {
    ref.reloadOn(const {});
    return ref.watch(placementsRepositoryProvider).detail(id);
  },
);

/// The inspector chart's history of one placement, from its opening to today
/// on the app's clock (or to its closing date). Auto-disposed, so the chart
/// reads today afresh each time the inspector opens.
final placementTimelineProvider = Provider.autoDispose
    .family<AsyncValue<List<TimelinePoint>>, String>((ref, id) {
      final today = ref.watch(clockProvider)();
      return ref
          .watch(placementDetailProvider(id))
          .whenData((detail) => placementTimeline(detail, today));
    });

/// The arguments of one link-candidates lookup.
typedef LinkQuery = ({
  String investmentId,
  int amountMinor,
  DateTime on,
  String? movementId,
});

/// Imported transfers that may have funded a movement of that amount.
final linkCandidatesProvider = FutureProvider.autoDispose
    .family<List<LinkCandidate>, LinkQuery>((ref, query) {
      return ref
          .watch(placementsRepositoryProvider)
          .linkCandidates(
            query.investmentId,
            amountMinor: query.amountMinor,
            on: query.on,
            movementId: query.movementId,
          );
    });

/// The placement the user picked in the table, or `null` before they pick
/// one; read through [PlacementsState.selectedIn].
final selectedPlacementProvider =
    NotifierProvider<core.SelectionNotifier, String?>(
      core.SelectionNotifier.new,
    );
