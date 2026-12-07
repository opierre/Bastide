import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A panel's state that carries the last write it refused beside its data.
///
/// The refusal lives *inside* the data rather than turning the whole
/// `AsyncValue` into an error: one refused click says nothing about the rows
/// the user is looking at, and blanking them to report it would lose more
/// than it explained. `copyWith` keeps the error as it is; this is the one
/// way to set or clear it.
abstract interface class ActionErrorState<S> {
  Object? get actionError;

  /// This state with [error] in the banner, or with the banner gone for `null`.
  S withActionError(Object? error);
}

/// A panel's state that a write reloads.
abstract interface class PanelState<S> implements ActionErrorState<S> {
  /// This freshly loaded state with the choices the user made on [previous]
  /// (a revealed list, a dismissed banner, a sort) carried over: they are
  /// things done to the panel, not facts about the data.
  S keepViewFlags(S previous);
}

/// The panel's action-error banner: shown by [reportError], dismissed by
/// [clearActionError].
mixin ActionErrors<S extends ActionErrorState<S>> on AsyncNotifier<S> {
  /// Shows [error] in the panel's banner, for a failure raised outside a
  /// write (a picture file the picker refused).
  void reportError(Object error) {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(current.withActionError(error));
  }

  void clearActionError() {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(current.withActionError(null));
  }
}

/// The panel's writes: each one reloads the panel without blanking it, and a
/// refusal lands where the user can act on it — in the form that asked, or in
/// the panel's banner.
///
/// Every write reloads rather than patching a row in place: the figures a
/// panel shows are derived server-side.
mixin PanelWrites<S extends PanelState<S>> on ActionErrors<S> {
  /// The panel's data as the server holds it now, under the filters on screen.
  @protected
  Future<S> load();

  /// Runs after each write that landed, before the reload: reports what the
  /// write changed to the rest of the app.
  @protected
  void afterWrite() {}

  /// Re-reads the panel without the loading silhouette, keeping the view
  /// flags. A failed reload turns the panel into its error state with a retry:
  /// the write has landed, so leaving the old rows up would hide it.
  ///
  /// With nothing loaded yet, the load in flight was read before the write,
  /// so it starts over instead.
  Future<void> silentReload() async {
    final previous = state.value;
    if (previous == null) {
      ref.invalidateSelf();
      return;
    }
    state = await AsyncValue.guard(
      () async => (await load()).keepViewFlags(previous),
    );
  }

  /// Runs a write a form issued, then reloads. A failure is rethrown: the
  /// form is still open and shows it where the user can fix it.
  Future<T> formWrite<T>(Future<T> Function() call) async {
    final result = await call();
    afterWrite();
    await silentReload();
    return result;
  }

  /// Runs a write the panel issued (a menu item, a confirmation), then
  /// reloads. Resolves to whether the write landed; a failure lands in the
  /// banner with the panel left standing.
  ///
  /// Every failure is kept, not only a refusal from the server: a sidecar
  /// that cannot be reached throws something else, and letting it escape
  /// would leave the click unanswered.
  Future<bool> panelWrite(Future<void> Function() call) async {
    try {
      await call();
    } on Object catch (error) {
      reportError(error);
      return false;
    }
    afterWrite();
    await silentReload();
    return true;
  }
}
