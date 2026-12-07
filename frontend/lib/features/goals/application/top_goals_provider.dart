import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/goals_repository.dart';
import '../domain/goal.dart';

/// The dashboard's « Objectifs » rows: up to four goals still in play (active
/// or reached), by creation order (`docs/design/04-dashboard.md` §5b).
///
/// One request, the table's goals only: the dashboard needs neither the
/// archived ones nor the savings balances the panel loads. The goals panel
/// invalidates it after each reload, so a write there reaches the dashboard.
final topGoalsProvider = FutureProvider.autoDispose<List<Goal>>((ref) async {
  ref.reloadOn(const {});
  final goals = await ref.watch(goalsRepositoryProvider).list();
  // Ties keep the API's order (`List.sort` is not stable on its own).
  final indexed = goals.indexed.toList()
    ..sort((a, b) {
      final byDate = a.$2.createdAt.compareTo(b.$2.createdAt);
      return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
    });
  return [for (final (_, goal) in indexed.take(4)) goal];
});
