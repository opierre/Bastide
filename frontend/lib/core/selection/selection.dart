import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../changes/data_change.dart';

/// The row a list/inspector panel has selected, by id; `null` when none is.
///
/// Held by id rather than as a row so a reload (an edited row, a quiet
/// refresh) keeps the selection on the fresh copy, and it survives leaving and
/// returning to the panel within a session. Each panel declares its own
/// provider of this notifier; what to show for the id is read through
/// [selectedIn] or the panel's own lookup.
class SelectionNotifier extends Notifier<String?> {
  @override
  String? build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    return null;
  }

  /// Selects the row [id] in a list that keeps its inspector beside it.
  void select(String? id) => state = id;

  /// Opens the detail of [id], for panels whose detail replaces the list.
  void open(String id) => state = id;

  /// Back to no selection: a detail panel returns to its list.
  void close() => state = null;

  /// Moves the selection [delta] rows through [ids] (`↑` `↓`), stopping at
  /// either end. With nothing selected, or a selection no longer in [ids], `↓`
  /// lands on the first row and `↑` on the last.
  void move(List<String> ids, int delta) {
    if (ids.isEmpty) return;
    final index = state == null ? -1 : ids.indexOf(state!);
    if (index == -1) {
      state = delta > 0 ? ids.first : ids.last;
      return;
    }
    state = ids[(index + delta).clamp(0, ids.length - 1)];
  }
}

/// The row of [items] an inspector shows for a selection of [id]: that row
/// when it is among [items], else the first one, so the inspector always shows
/// something once the list has rows. `null` only when [items] is empty.
T? selectedIn<T>(Iterable<T> items, String? id, String Function(T) idOf) =>
    items.where((item) => idOf(item) == id).firstOrNull ?? items.firstOrNull;
