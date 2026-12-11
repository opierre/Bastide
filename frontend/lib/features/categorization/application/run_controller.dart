import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;

import '../../../core/changes/data_change.dart';
import '../../../core/runs/run_event.dart';
import '../../../core/runs/run_tracker.dart';
import '../data/categorization_repository.dart';
import '../domain/categorization_run.dart';

/// What the review queue knows about the current run.
@immutable
class RunState {
  const RunState({
    this.run,
    this.isStarting = false,
    this.error,
    this.isBannerDismissed = false,
  });

  /// The run being followed, or the last one that finished. `null` before the
  /// user has asked for one this session.
  final CategorizationRun? run;

  /// A start or cancel request is in flight.
  final bool isStarting;

  /// The failure of the last start/cancel, or of re-reading the run. Reported
  /// plainly beside the queue, never as an error wall — the queue works
  /// without a run.
  final Object? error;

  /// The user closed the terminal banner. Kept in state rather than in the
  /// banner's own `State` so the banner does not come back on every list
  /// refresh.
  final bool isBannerDismissed;

  bool get isRunning => run != null && run!.status.isInFlight;

  RunState copyWith({
    CategorizationRun? run,
    bool? isStarting,
    Object? error,
    bool clearError = false,
    bool? isBannerDismissed,
  }) => RunState(
    run: run ?? this.run,
    isStarting: isStarting ?? this.isStarting,
    error: clearError ? null : (error ?? this.error),
    isBannerDismissed: isBannerDismissed ?? this.isBannerDismissed,
  );
}

/// Starts a categorization run and follows it to a terminal status with a
/// [RunTracker] (socket events, and `GET /categorization/runs/{id}` when the
/// socket cannot say on its own).
///
/// `autoDispose`, but kept alive while a run is starting or in flight: the
/// badge and the queue must follow it even with no panel watching (a run an
/// import started on the imports panel). Once it ends, the controller goes
/// with the last panel watching it, and the shared socket with it.
class RunController extends Notifier<RunState> {
  /// The views showing labels reload at most this often while a run commits
  /// batches.
  static const progressReloadInterval = Duration(seconds: 2);

  late RunTracker<CategorizationRun> _tracker;

  /// The current [RunState.error] was set by a failed re-read, so a later
  /// successful one may clear it. An error from start/cancel is left alone.
  bool _errorFromRefresh = false;

  KeepAliveLink? _keepAlive;

  @override
  RunState build() {
    ref.reloadOn(const {});
    listenSelf((_, next) {
      if (next.isStarting || next.isRunning) {
        _keepAlive ??= ref.keepAlive();
      } else {
        _keepAlive?.close();
        _keepAlive = null;
      }
    });
    _tracker = RunTracker(
      ref,
      idOf: (run) => run.id,
      fetchSnapshot: (id) =>
          ref.read(categorizationRepositoryProvider).getRun(id),
      applyEvent: _withEvent,
      isTerminal: (run) => run.status.isTerminal,
      progressOf: (run) => run.processedCount,
      onChanged: _onRunChanged,
      onRefreshError: _onRefreshError,
    );
    return const RunState();
  }

  /// Asks for a run over [scope]. Requesting one while another is in flight
  /// returns the in-flight run, so this is also how the panel
  /// re-attaches to a run it already started.
  Future<void> start({
    String? accountId,
    bool includeLinkedCards = false,
    RunScope scope = RunScope.pending,
  }) async {
    if (state.isStarting || state.isRunning) return;
    state = state.copyWith(
      isStarting: true,
      clearError: true,
      isBannerDismissed: false,
    );
    _errorFromRefresh = false;
    try {
      final run = await ref
          .read(categorizationRepositoryProvider)
          .startRun(
            accountId: accountId,
            scope: scope,
            includeLinkedCards: includeLinkedCards,
          );
      state = RunState(run: run);
      _tracker.follow(run);
    } catch (error) {
      state = state.copyWith(isStarting: false, error: error);
    }
  }

  /// Follows the run [runId] that something else started (an import, with
  /// local AI on), as if the user had started it here: the banner, the labels
  /// reloaded per batch and once at the end. Ignored while a run is followed.
  Future<void> follow(String runId) async {
    if (state.isStarting || state.isRunning) return;
    // Synchronously, before the read: keeps this controller alive meanwhile.
    state = state.copyWith(
      isStarting: true,
      clearError: true,
      isBannerDismissed: false,
    );
    _errorFromRefresh = false;
    try {
      final run = await ref
          .read(categorizationRepositoryProvider)
          .getRun(runId);
      if (!ref.mounted) return;
      state = RunState(run: run);
      _tracker.follow(run);
    } catch (error) {
      if (ref.mounted) state = state.copyWith(isStarting: false, error: error);
    }
  }

  /// Starts a `pending` run over exactly the rows the « À vérifier » tab
  /// lists: the whole queue, every account, since the tab reads none of the
  /// list's filters ([TransactionFilters.isReviewTab]). A run never revisits a
  /// row a rule or the user has settled, so the queue is exactly its input.
  Future<void> startFromQueue() => start();

  /// Cancels the run in flight. The executor stops after the batch it is on;
  /// the response already carries the cancelled run.
  Future<void> cancel() async {
    final current = state.run;
    if (current == null || current.status.isTerminal) return;
    try {
      final cancelled = await ref
          .read(categorizationRepositoryProvider)
          .cancelRun(current.id);
      _tracker.apply(cancelled);
    } catch (error) {
      _errorFromRefresh = false;
      state = state.copyWith(error: error);
    }
  }

  void dismissBanner() => state = state.copyWith(isBannerDismissed: true);

  /// Keeps the state, and the views showing categories, in step with the rows
  /// the run has committed.
  void _onRunChanged(CategorizationRun? previous, CategorizationRun next) {
    state = state.copyWith(run: next, isStarting: false);

    // Progress is committed per batch, so a moved `processed_count` means rows
    // have actually changed server-side — that is what lets rows leave the
    // queue while the user watches. Every view showing labels reloads on it,
    // so batches are coalesced to one reload per interval. A terminal status
    // reports at once, for the last batch.
    final advanced =
        previous == null || previous.processedCount != next.processedCount;
    final finished =
        previous != null &&
        previous.status.isInFlight &&
        next.status.isTerminal;
    if (finished) {
      ref.reportChange(DataChange.labels);
    } else if (advanced) {
      ref.reportChange(DataChange.labels, atMostEvery: progressReloadInterval);
    }
  }

  void _onRefreshError(Object? error) {
    if (error != null) {
      _errorFromRefresh = true;
      state = state.copyWith(error: error);
    } else if (_errorFromRefresh) {
      _errorFromRefresh = false;
      state = state.copyWith(clearError: true);
    }
  }

  static CategorizationRun _withEvent(CategorizationRun run, RunEvent event) =>
      run.withProgress(
        status: _statusOf(event, run),
        totalCount: event.total,
        processedCount: event.done,
        assignedCount: event.counts['assigned'],
        deferredCount: event.counts['deferred'],
        failedCount: event.counts['failed'],
        errorMessage: event.errorMessage,
      );

  static RunStatus _statusOf(RunEvent event, CategorizationRun current) =>
      switch (event.type) {
        RunEventType.started || RunEventType.progress => RunStatus.running,
        RunEventType.finished =>
          (event.counts['failed'] ?? current.failedCount) > 0
              ? RunStatus.partial
              : RunStatus.success,
        RunEventType.failed => RunStatus.failed,
        RunEventType.cancelled => RunStatus.cancelled,
      };
}

final runControllerProvider = NotifierProvider<RunController, RunState>(
  RunController.new,
  isAutoDispose: true,
);

/// Whether to show any stage-2 UI at all.
///
/// Resolves to [AiAvailability.unavailable] on failure rather than surfacing an
/// error: the app is fully usable with no runtime, and a broken health probe
/// must never become an error wall over the review queue (ai-categorization
/// skill, graceful degradation).
final aiAvailabilityProvider = FutureProvider<AiAvailability>((ref) async {
  // The AI toggle in Préférences.
  ref.reloadOn(const {DataChange.preferences});
  try {
    return await ref.read(categorizationRepositoryProvider).readAvailability();
  } catch (_) {
    return AiAvailability.unavailable;
  }
});
