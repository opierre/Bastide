import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// A kind of change to the user's data, as far as the views derived from it
/// care.
///
/// Writers say what they changed ([DataChanges.reportChange]); views say what
/// they depend on ([DataChanges.reloadOn]). Neither names the other, so a new
/// panel that shows derived data subscribes to its kinds and no writer has to
/// learn about it.
///
/// Kept short on purpose: a kind earns its place only when some view has to
/// tell it apart from the others.
enum DataChange {
  /// Rows were added to the ledger or removed from it: an import.
  ledger,

  /// What existing rows are labelled with: their category (a manual edit,
  /// « Confirmer », a rules run, a settlement rule), the merchant logo the
  /// rules give them, or the recurring series they belong to (and whether
  /// that series is archived).
  labels,

  /// Balances or holdings outside the ledger: an account created, edited,
  /// linked or archived, a placement, a property, a loan.
  balances,

  /// The rule set, written from outside the rules panel (a card's settlement
  /// rule). The rules panel's own writes patch its list in place.
  rules,

  /// The category catalog: a category created, renamed, recoloured, moved or
  /// deleted. Readers of the catalog itself (`categoriesControllerProvider`)
  /// see the write at once; this is for views that carry a category's name or
  /// colour in their own payload, such as the dashboard's spending by
  /// category.
  categories,

  /// A preference a derived view computes with: the savings-rate goal, the AI
  /// toggle.
  preferences,

  /// The declared monthly income the debt ratio runs on, which Crédits and
  /// Simulateur both compute with.
  income,

  /// The whole profile was replaced (a restore) or emptied (a reset). Every
  /// view that subscribes to anything also reloads on this one.
  profile,
}

/// One counter per kind: a report bumps it, and the views listening to it
/// reload. Separate providers rather than one carrying a set, so two kinds
/// reported while a view was paused both reach it when it resumes.
class _ChangeCount extends Notifier<int> {
  _ChangeCount(this.change);

  final DataChange change;

  /// Open while a throttled report has bumped the count and the next one must
  /// wait; [_due] says one came in meanwhile.
  Timer? _window;
  bool _due = false;

  @override
  int build() {
    ref.onDispose(() => _window?.cancel());
    return 0;
  }

  /// Bumps now. Covers any throttled report still waiting, so that one is
  /// dropped rather than reloading every view a second time.
  void bump() {
    _window?.cancel();
    _window = null;
    _due = false;
    state++;
  }

  /// Bumps now if no throttled bump happened in the last [interval], else once
  /// when it has elapsed, however many reports came in meanwhile.
  void bumpAtMostEvery(Duration interval) {
    if (_window != null) {
      _due = true;
      return;
    }
    state++;
    _window = Timer(interval, () {
      _window = null;
      if (!_due) return;
      _due = false;
      bumpAtMostEvery(interval);
    });
  }
}

final _changeCountProvider =
    NotifierProvider.family<_ChangeCount, int, DataChange>(_ChangeCount.new);

/// How many times [change] was reported, for a test to see what a writer
/// reported. Views subscribe through [DataChanges.reloadOn], never this.
@visibleForTesting
ProviderListenable<int> dataChangeCount(DataChange change) =>
    _changeCountProvider(change);

extension DataChanges on Ref {
  /// Tells every view depending on [change] that it is stale. Call it once the
  /// write has landed.
  ///
  /// A writer that reports in a stream — a categorization run, once per batch
  /// — passes [atMostEvery]: the views then reload at most once per interval,
  /// the reports in between coalesced into one at its end. Its last report
  /// goes without it, so the views reload right away on the final state and
  /// the coalesced one still waiting is dropped.
  void reportChange(DataChange change, {Duration? atMostEvery}) {
    final count = read(_changeCountProvider(change).notifier);
    if (atMostEvery == null) {
      count.bump();
    } else {
      count.bumpAtMostEvery(atMostEvery);
    }
  }

  /// Reloads the provider calling this — from its `build`, before any
  /// `await` — whenever one of [changes] is reported, and always on
  /// [DataChange.profile].
  ///
  /// By default the provider is invalidated: one being watched re-fetches
  /// while still showing its last value, one nobody watches re-fetches on its
  /// next read. A provider that reloads differently — keeping its filters, or
  /// never showing an error for a refresh nobody asked for — passes [refresh],
  /// called with the kind reported. A replaced profile is always an
  /// invalidation: nothing the provider held still describes the user's data.
  ///
  /// While nobody watches the provider, [refresh] waits until someone does,
  /// once per kind however many reports came in meanwhile: a categorization
  /// run reports as its batches land, and a hidden panel has no reason to
  /// re-fetch each time.
  void reloadOn(
    Set<DataChange> changes, {
    void Function(DataChange change)? refresh,
  }) {
    final pending = <DataChange>{};
    if (refresh != null) {
      void flush() {
        if (!mounted) return;
        final due = [...pending];
        pending.clear();
        due.forEach(refresh);
      }

      // A resume covers a panel coming back on screen; a new listener covers
      // a provider that was only ever read, never watched. Out of the
      // life-cycle callback, where Riverpod forbids touching providers.
      void flushSoon() {
        if (pending.isNotEmpty) scheduleMicrotask(flush);
      }

      onResume(flushSoon);
      onAddListener(flushSoon);
    }

    for (final change in {...changes, DataChange.profile}) {
      listen(_changeCountProvider(change), (_, _) {
        if (refresh == null || change == DataChange.profile) {
          invalidateSelf();
        } else if (isPaused) {
          pending.add(change);
        } else {
          refresh(change);
        }
      });
    }
  }
}
