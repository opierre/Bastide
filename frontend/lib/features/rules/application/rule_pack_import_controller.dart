import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../../core/runs/run_tracker.dart';
import '../data/rule_packs_repository.dart';
import '../domain/rule_pack.dart';
import 'rule_packs_controller.dart';
import 'rules_controller.dart';

/// What the import sheet knows about the import it started.
@immutable
class RulePackImportState {
  const RulePackImportState({this.isStarting = false, this.run, this.error});

  /// The start request is in flight.
  final bool isStarting;

  /// The import being followed, or the one that ended. `null` before
  /// « Importer ».
  final RulePackImportRun? run;

  /// The failure of the start request, or of re-reading the run.
  final Object? error;

  /// Started and not ended yet: the sheet locks its form.
  bool get isInFlight => isStarting || (run != null && !run!.status.isTerminal);

  /// The run has logos to download: the sheet shows the progress bar while
  /// it runs and the result in place once it is done. With none, the import
  /// ends as it always did, with a toast.
  bool get hasLogoDownloads => run != null && run!.logoTotal > 0;

  bool get isDownloading => hasLogoDownloads && !run!.status.isTerminal;

  /// The import's result, once it finished.
  RulePackImportResult? get result =>
      run?.status == RulePackImportRunStatus.finished ? run!.result : null;

  /// The run itself ended in failure (not a request that could not be made).
  bool get hasFailed => run?.status == RulePackImportRunStatus.failed;
}

/// Starts a pack import in the background and follows it to its end with a
/// [RunTracker], the logo downloads step by step. Only the run's REST snapshot
/// carries the result (failed logos included), so the tracker reads it once
/// at the end.
class RulePackImportController extends Notifier<RulePackImportState> {
  late RunTracker<RulePackImportRun> _tracker;

  @override
  RulePackImportState build() {
    _tracker = RunTracker(
      ref,
      idOf: (run) => run.id,
      fetchSnapshot: (id) =>
          ref.read(rulePacksRepositoryProvider).getImportRun(id),
      // A terminal event leaves the run running until the snapshot answers:
      // the event says the run ended, but only the snapshot carries what it
      // did.
      applyEvent: (run, event) =>
          run.withProgress(logoDone: event.done, logoTotal: event.total),
      isTerminal: (run) => run.status.isTerminal,
      progressOf: (run) => run.logoDone,
      onChanged: _onRunChanged,
      onRefreshError: (error) {
        if (error != null) {
          state = RulePackImportState(run: state.run, error: error);
        }
      },
    );
    return const RulePackImportState();
  }

  /// Imports a pack the user has seen the report for.
  ///
  /// [downloadLogos] lets the backend fetch the pack's linked logos from
  /// Wikimedia; off, only embedded logos are attached and nothing is fetched.
  Future<void> start(
    PendingRulePack pending, {
    bool applyNow = false,
    bool downloadLogos = false,
  }) async {
    if (state.isInFlight) return;
    state = const RulePackImportState(isStarting: true);
    try {
      final run = await ref
          .read(rulePacksRepositoryProvider)
          .startImport(
            pack: pending.pack,
            builtinId: pending.builtinId,
            applyNow: applyNow,
            downloadLogos: downloadLogos,
          );
      if (!ref.mounted) return;
      _tracker.follow(run);
    } catch (error) {
      if (!ref.mounted) return;
      state = RulePackImportState(error: error);
    }
  }

  void _onRunChanged(RulePackImportRun? previous, RulePackImportRun next) {
    state = RulePackImportState(run: next);
    // Once per run, when it ends.
    if (!next.status.isTerminal || (previous?.status.isTerminal ?? false)) {
      return;
    }
    // The rules are written before the logos are fetched, so even a failed
    // run may have created some: the list is reloaded either way.
    ref.invalidate(rulesControllerProvider);
    // A bundled pack is recorded as imported with its rules: stop offering it.
    ref.invalidate(builtinPacksProvider);
    if ((next.result?.recategorizedCount ?? 0) > 0) {
      ref.reportChange(DataChange.labels);
    }
  }
}

/// `autoDispose`: the run's subscription belongs to the import sheet watching
/// it, and a sheet opened later starts from a blank state. The tracker also
/// lets go of a progress stream that ended, so a run still going while the
/// sheet is open subscribes again rather than stalling.
final rulePackImportControllerProvider =
    NotifierProvider<RulePackImportController, RulePackImportState>(
      RulePackImportController.new,
      isAutoDispose: true,
    );
