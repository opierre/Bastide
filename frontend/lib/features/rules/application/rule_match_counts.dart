import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/rules_repository.dart';
import 'rules_controller.dart';

/// How many transactions each rule currently classes, keyed by rule id: the
/// « Correspondances » column of the rules table (`docs/design/08`).
///
/// Watches the rule list, so an edit, a reorder or a toggle counts again: each
/// one changes which rule reaches a row first; and rows imported or relabelled
/// (a run of the rules) count again too. While a recount is in flight the
/// previous counts stay on screen.
final ruleMatchCountsProvider = FutureProvider<Map<String, int>>((ref) {
  ref.reloadOn(const {DataChange.ledger, DataChange.labels});
  ref.watch(rulesControllerProvider);
  return ref.read(rulesRepositoryProvider).matchCounts();
});
