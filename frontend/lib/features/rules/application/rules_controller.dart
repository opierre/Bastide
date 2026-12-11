import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/rules_repository.dart';
import '../domain/rule.dart';

/// The priority-ordered rule list.
///
/// Reordering and enabling are **optimistic**: the list moves under the
/// pointer, the patches follow, and a failure puts the previous order back with
/// the error raised to the caller. A drag that visibly snapped back after a
/// round trip would read as a broken list even when the write succeeded.
class RulesController extends AsyncNotifier<List<Rule>> {
  @override
  Future<List<Rule>> build() {
    ref.reloadOn(const {DataChange.rules});
    return ref.read(rulesRepositoryProvider).list();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(rulesRepositoryProvider).list(),
    );
  }

  /// One past the highest priority, so a new rule lists last. Not the count:
  /// deleting a rule leaves a gap, and `count + 1` would land inside the order.
  int get nextPriority =>
      (state.value ?? const <Rule>[]).fold(
        0,
        (top, r) => max(top, r.priority),
      ) +
      1;

  /// Creates a rule. A new rule is filed last by default — it has to fall
  /// through the existing set to be worth adding — unless the caller pins a
  /// [priority] itself.
  Future<Rule> create({
    required RuleMatchField matchField,
    required RuleMatchType matchType,
    required String pattern,
    required String categoryId,
    bool enabled = true,
    int? priority,
  }) async {
    final rules = state.value ?? const <Rule>[];
    final created = await ref
        .read(rulesRepositoryProvider)
        .create(
          priority: priority ?? nextPriority,
          matchField: matchField,
          matchType: matchType,
          pattern: pattern,
          categoryId: categoryId,
          enabled: enabled,
        );
    state = AsyncValue.data(_sorted([...rules, created]));
    return created;
  }

  /// Creates a rule out of a correction and folds it into the list.
  ///
  /// Goes through the controller rather than straight to the repository so the
  /// rules panel is already correct the next time it opens — a rule the user
  /// created from the review queue that only appears after a reload reads as a
  /// rule that wasn't saved.
  Future<RuleFromTransactionResult> createFromTransaction({
    required String transactionId,
    required RuleMatchField matchField,
    required RuleMatchType matchType,
    required String pattern,
    required String categoryId,
    required bool applyNow,
  }) async {
    final result = await ref
        .read(rulesRepositoryProvider)
        .createFromTransaction(
          transactionId: transactionId,
          matchField: matchField,
          matchType: matchType,
          pattern: pattern,
          categoryId: categoryId,
          applyNow: applyNow,
        );
    state = AsyncValue.data(
      _sorted([...state.value ?? const <Rule>[], result.rule]),
    );
    // Only when the rule actually moved rows: `applyNow` off writes a rule and
    // nothing else, and the corrected row itself already came back from the
    // category patch that opened this.
    if (result.recategorizedCount > 0) ref.reportChange(DataChange.labels);
    return result;
  }

  Future<Rule> updateRule(
    String id, {
    RuleMatchField? matchField,
    RuleMatchType? matchType,
    String? pattern,
    String? categoryId,
    bool? enabled,
    int? priority,
  }) async {
    final updated = await ref
        .read(rulesRepositoryProvider)
        .update(
          id,
          matchField: matchField,
          matchType: matchType,
          pattern: pattern,
          categoryId: categoryId,
          enabled: enabled,
          priority: priority,
        );
    state = AsyncValue.data(
      _sorted([
        for (final rule in state.value ?? const <Rule>[])
          if (rule.id == id) updated else rule,
      ]),
    );
    // A new pattern or priority can move a logo onto other rows.
    if (updated.logo != null) ref.reportChange(DataChange.labels);
    return updated;
  }

  /// Folds in a rule whose logo was just uploaded, replaced or removed, and
  /// re-reads the rows that show it.
  Future<void> logoChanged(Rule rule) async {
    state = AsyncValue.data([
      for (final entry in state.value ?? const <Rule>[])
        if (entry.id == rule.id) rule else entry,
    ]);
    ref.reportChange(DataChange.labels);
  }

  Future<void> delete(String id) async {
    final hadLogo = _hasLogo(id);
    await ref.read(rulesRepositoryProvider).delete(id);
    state = AsyncValue.data([
      for (final rule in state.value ?? const <Rule>[])
        if (rule.id != id) rule,
    ]);
    if (hadLogo) ref.reportChange(DataChange.labels);
  }

  /// Moves the rule at [oldIndex] to [newIndex] and renumbers the list `1..n`.
  ///
  /// Only the rules whose priority actually changed are patched — dragging the
  /// last rule up one place is two writes, not twenty — and the whole move is
  /// rolled back if any of them fails, because a half-applied reorder is an
  /// evaluation order neither the user nor the list is showing.
  Future<void> reorder(int oldIndex, int newIndex) async {
    final previous = state.value;
    if (previous == null || oldIndex == newIndex) return;

    final moved = [...previous];
    final rule = moved.removeAt(oldIndex);
    moved.insert(newIndex, rule);

    final renumbered = [
      for (final (index, entry) in moved.indexed)
        entry.copyWith(priority: index + 1),
    ];
    state = AsyncValue.data(renumbered);

    final byId = {for (final entry in previous) entry.id: entry};
    try {
      for (final entry in renumbered) {
        if (byId[entry.id]?.priority == entry.priority) continue;
        await ref
            .read(rulesRepositoryProvider)
            .update(entry.id, priority: entry.priority);
      }
    } catch (_) {
      state = AsyncValue.data(previous);
      rethrow;
    }
    // Which rule's logo a row shows follows priority.
    if (renumbered.any((entry) => entry.logo != null)) {
      ref.reportChange(DataChange.labels);
    }
  }

  /// Flips a rule's `enabled` flag, optimistically.
  Future<void> setEnabled(String id, bool enabled) async {
    final previous = state.value;
    if (previous == null) return;

    state = AsyncValue.data([
      for (final rule in previous)
        if (rule.id == id) rule.copyWith(enabled: enabled) else rule,
    ]);

    try {
      await ref.read(rulesRepositoryProvider).update(id, enabled: enabled);
    } catch (_) {
      state = AsyncValue.data(previous);
      rethrow;
    }
    // A disabled rule's logo leaves its rows.
    if (_hasLogo(id)) ref.reportChange(DataChange.labels);
  }

  /// Re-runs the rules over existing transactions and returns the count the
  /// toast reports.
  ///
  /// The count is the toast's; the change it reports is what makes the rest
  /// of the app agree with it. A bulk recategorization the user is told
  /// about but cannot see anywhere reads as one that silently failed.
  Future<int> apply() async {
    final count = await ref.read(rulesRepositoryProvider).apply();
    if (count > 0) ref.reportChange(DataChange.labels);
    return count;
  }

  bool _hasLogo(String id) =>
      state.value?.any((rule) => rule.id == id && rule.logo != null) ?? false;

  /// Priority order, as the backend lists them — kept locally so an optimistic
  /// insert lands where the next reload would put it.
  List<Rule> _sorted(List<Rule> rules) =>
      [...rules]..sort((a, b) => a.priority.compareTo(b.priority));
}

final rulesControllerProvider =
    AsyncNotifierProvider<RulesController, List<Rule>>(RulesController.new);
