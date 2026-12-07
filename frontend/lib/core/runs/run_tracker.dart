import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'run_event.dart';
import 'run_progress_client.dart';
import 'run_progress_provider.dart';

/// Follows one background run of kind [R] to its end over the shared run
/// progress socket, for the controller that started it.
///
/// Progress comes from the socket's events. The run's REST snapshot is read
/// only when the socket cannot say on its own: a (re)connection that does not
/// know the run, a failed or dropped socket, a stream that ended (the shared
/// client was replaced: backend restart, new session), and once at the end,
/// since only the snapshot carries the run's final row. There is no timer.
///
/// The tracker owns the subscription, the "never move backwards" guard and
/// the one-at-a-time re-read. The controller keeps its state and side effects
/// in [onChanged] and [onRefreshError]. It is disposed with the [Ref] it is
/// built on.
class RunTracker<R> {
  RunTracker(
    this._ref, {
    required this.idOf,
    required this.fetchSnapshot,
    required this.applyEvent,
    required this.isTerminal,
    required this.progressOf,
    required this.onChanged,
    required this.onRefreshError,
  }) {
    _ref.onDispose(_unwatch);
  }

  final Ref _ref;
  final String Function(R run) idOf;

  /// Reads the run's REST snapshot.
  final Future<R> Function(String runId) fetchSnapshot;

  /// [run] moved on by one socket event. A terminal event may leave the run
  /// in flight: the snapshot read that follows settles how it ended.
  final R Function(R run, RunEvent event) applyEvent;
  final bool Function(R run) isTerminal;

  /// Units done so far, which only grow while the run is in flight.
  final int Function(R run) progressOf;

  /// The followed run changed; [previous] is `null` for a newly followed run.
  final void Function(R? previous, R next) onChanged;

  /// A re-read failed with `error`, or succeeded (`null`) after one did.
  /// Not reaching the sidecar is not the run failing: it runs server-side and
  /// may well finish.
  final void Function(Object? error) onRefreshError;

  R? _run;
  String? _watchedId;

  /// The client whose stream for [_endedId] ended. Never watched again for
  /// that run: a stream that ends at once would otherwise loop.
  RunProgressClient? _endedClient;
  String? _endedId;
  StreamSubscription<RunUpdate>? _progress;
  bool _refreshing = false;

  /// A re-read was asked for while one was in flight; run another after it,
  /// so the last answer applied is never older than the last reason to ask.
  bool _refreshAgain = false;

  /// The run being followed, or the last one that ended.
  R? get run => _run;

  /// Starts following [run], dropping whatever was followed before.
  void follow(R run) {
    _run = null;
    apply(run);
  }

  /// Takes [next], a newer state of the followed run, unless it is older than
  /// what is already known (a REST read landing after a newer socket event).
  void apply(R next) {
    final previous = _run;
    final fresh = previous == null || !_isStale(previous, next);
    if (fresh) {
      _run = next;
      onChanged(previous, next);
    }
    // Even a stale answer re-subscribes a run whose stream had ended.
    _syncSubscription();
  }

  bool _isStale(R current, R next) {
    // Terminal to terminal is allowed: the final snapshot corrects what the
    // terminal event could only guess.
    if (isTerminal(current)) return !isTerminal(next);
    return !isTerminal(next) && progressOf(next) < progressOf(current);
  }

  void _syncSubscription() {
    final run = _run;
    if (run == null || isTerminal(run)) {
      _unwatch();
      return;
    }
    final runId = idOf(run);
    if (_progress != null && _watchedId == runId) return;
    _unwatch();
    final client = _ref.read(runProgressClientProvider);
    if (identical(client, _endedClient) && runId == _endedId) return;
    _watchedId = runId;
    _progress = client
        .watch(runId)
        .listen(_onUpdate, onDone: () => _onDone(client, runId));
  }

  /// The stream ends when the shared client is replaced (logout, new session,
  /// backend restart). Forget it, and read the run once: if it is still going,
  /// that read subscribes again on the new client.
  void _onDone(RunProgressClient client, String runId) {
    _endedClient = client;
    _endedId = runId;
    _progress = null;
    _watchedId = null;
    if (!_ref.mounted) return;
    if (_run case final run? when !isTerminal(run)) unawaited(_refresh());
  }

  void _unwatch() {
    final progress = _progress;
    _progress = null;
    _watchedId = null;
    if (progress != null) unawaited(progress.cancel());
  }

  void _onUpdate(RunUpdate update) {
    switch (update) {
      case RunEventUpdate(:final event):
        _onEvent(event);
      case RunResync(:final latest):
        // Not on the bus: either not started yet or it ended while no socket
        // was open. Only the REST snapshot can tell which.
        if (latest == null) {
          unawaited(_refresh());
        } else {
          _onEvent(latest);
        }
      case RunConnectionLost():
        // Events may be lost until the socket is back; one read per failed
        // attempt (spaced by the client's backoff) keeps the progress honest,
        // and catches a run that ended meanwhile.
        unawaited(_refresh());
    }
  }

  void _onEvent(RunEvent event) {
    final current = _run;
    if (current == null ||
        idOf(current) != event.runId ||
        isTerminal(current)) {
      return;
    }
    apply(applyEvent(current, event));
    // The event says the run ended, not what it did: read the final row once.
    if (event.type.isTerminal) unawaited(_refresh());
  }

  /// Re-reads the run's REST snapshot, one request at a time.
  Future<void> _refresh() async {
    final current = _run;
    if (current == null) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    try {
      final run = await fetchSnapshot(idOf(current));
      if (!_ref.mounted) return;
      // Another run was followed while this one was being read.
      if (_run case final now? when idOf(now) != idOf(run)) return;
      onRefreshError(null);
      apply(run);
    } catch (error) {
      if (!_ref.mounted) return;
      onRefreshError(error);
    } finally {
      _refreshing = false;
      if (_refreshAgain && _ref.mounted) {
        _refreshAgain = false;
        unawaited(_refresh());
      }
    }
  }
}
