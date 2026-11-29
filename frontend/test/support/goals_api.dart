import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/goals/domain/goal_allocation.dart';

import 'fake_api.dart';

String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);

/// A [Goal] as `/goals` sends it.
Map<String, dynamic> goalJson(Goal goal) => {
  'id': goal.id,
  'name': goal.name,
  'target_minor': goal.targetMinor,
  'currency': goal.currency,
  'target_date': _day(goal.targetDate),
  'icon': goal.icon,
  'color': goal.color,
  'status': goal.status.wireValue,
  'progress_minor': goal.progressMinor,
  'progress_pct': goal.progressPct,
  'reached_on': _day(goal.reachedOn),
  'image_updated_at': goal.imageUpdatedAt?.toIso8601String(),
  'created_at': goal.createdAt.toIso8601String(),
  'updated_at': goal.updatedAt.toIso8601String(),
};

/// A [GoalAllocation] as `/goals/{id}/allocations` sends it.
Map<String, dynamic> allocationJson(GoalAllocation allocation) => {
  'id': allocation.id,
  'goal_id': allocation.goalId,
  'amount_minor': allocation.amountMinor,
  'allocated_on': _day(allocation.allocatedOn),
  'note': allocation.note,
  'created_at': allocation.createdAt.toIso8601String(),
};

/// The `/goals` endpoints over in-memory goals: archiving, restoring and
/// deleting change what the next read returns. The savings accounts are what
/// `GET /accounts` answers, unless the test serves accounts itself.
class GoalsApi {
  GoalsApi(
    this.api, {
    List<Goal> goals = const [],
    List<Goal> archived = const [],
    List<SavingsAccount> savingsAccounts = const [],
    Map<String, List<GoalAllocation>> allocations = const {},
    bool failLoad = false,
    bool serveAccounts = true,
  }) : goals = [
         for (final goal in [...goals, ...archived]) goalJson(goal),
       ] {
    api.on('GET', '/goals', (call) {
      if (failLoad) {
        throw const ApiFailure(code: 'INTERNAL_ERROR', message: 'boom');
      }
      final archivedOnly = call.query?['status'] == 'archived';
      return [
        for (final goal in this.goals)
          if ((goal['status'] == 'archived') == archivedOnly) goal,
      ];
    });
    api.on('POST', '/goals', (call) {
      final goal = {
        'id': 'goal-${this.goals.length + 1}',
        'currency': 'EUR',
        'target_date': null,
        'status': 'active',
        'progress_minor': 0,
        'progress_pct': 0.0,
        'reached_on': null,
        'image_updated_at': null,
        'created_at': '2026-05-01T00:00:00Z',
        'updated_at': '2026-05-01T00:00:00Z',
        ...call.json,
      };
      this.goals.add(goal);
      return goal;
    });
    api.on('PATCH', '/goals/:id', (call) {
      final goal = _find(call.params['id']!)..addAll(call.json);
      return goal;
    });
    api.on('DELETE', '/goals/:id', (call) {
      this.goals.remove(_find(call.params['id']!));
      return null;
    });
    api.on('DELETE', '/goals/:id/image', (call) {
      return _find(call.params['id']!)..['image_updated_at'] = null;
    });
    api.on(
      'GET',
      '/goals/:id/allocations',
      (call) => [
        for (final allocation
            in allocations[call.params['id']] ?? const <GoalAllocation>[])
          allocationJson(allocation),
      ],
    );
    api.on(
      'POST',
      '/goals/:id/allocations',
      (call) => {
        'id': 'alloc-new',
        'goal_id': call.params['id'],
        'note': null,
        'created_at': '2026-05-01T00:00:00Z',
        ...call.json,
      },
    );
    api.on('DELETE', '/goals/:id/allocations/:allocationId', (_) => null);
    if (serveAccounts) {
      api.reply('GET', '/accounts', [
        for (final account in savingsAccounts)
          {
            'id': account.id,
            'type': 'savings',
            'archived': false,
            'balance_minor': account.balanceMinor,
            'currency': account.currency,
          },
      ]);
    }
  }

  final FakeApi api;

  /// Every goal, active or archived, as the backend holds it.
  final List<Map<String, dynamic>> goals;

  Map<String, dynamic> _find(String id) =>
      goals.firstWhere((goal) => goal['id'] == id);

  List<String> _ids(String method, String path) => [
    for (final call in api.callsTo(method, path)) call.params['id']!,
  ];

  /// The bodies of every `POST /goals`.
  List<Map<String, dynamic>> get created => [
    for (final call in api.callsTo('POST', '/goals')) call.json,
  ];

  /// The `(goal id, body)` of every allocation posted.
  List<(String, Map<String, dynamic>)> get allocated => [
    for (final call in api.callsTo('POST', '/goals/:id/allocations'))
      (call.params['id']!, call.json),
  ];

  List<String> get archivedIds => [
    for (final call in api.callsTo('PATCH', '/goals/:id'))
      if (call.json['status'] == 'archived') call.params['id']!,
  ];

  List<String> get restoredIds => [
    for (final call in api.callsTo('PATCH', '/goals/:id'))
      if (call.json['status'] == 'active') call.params['id']!,
  ];

  List<String> get deletedIds => _ids('DELETE', '/goals/:id');

  List<String> get removedImageIds => _ids('DELETE', '/goals/:id/image');

  List<(String, String)> get deletedAllocations => [
    for (final call in api.callsTo(
      'DELETE',
      '/goals/:id/allocations/:allocationId',
    ))
      (call.params['id']!, call.params['allocationId']!),
  ];
}
