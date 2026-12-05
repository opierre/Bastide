import 'package:bastide/core/runs/run_event.dart';

import 'fake_api.dart';

const categorizationRunId = 'run-1';

/// A `CategorizationRunRead` on the wire, with invented values.
Map<String, dynamic> categorizationRunJson({
  String id = categorizationRunId,
  String status = 'running',
  int total = 213,
  int processed = 0,
  int assigned = 0,
  int deferred = 0,
  int failed = 0,
  String? errorMessage,
}) => {
  'id': id,
  'account_id': null,
  'import_batch_id': null,
  'trigger': 'manual',
  'status': status,
  'model_tag': 'gemma-4-e4b',
  'total_count': total,
  'processed_count': processed,
  'assigned_count': assigned,
  'deferred_count': deferred,
  'failed_count': failed,
  'error_message': errorMessage,
  'started_at': '2026-05-14T10:00:00Z',
  'finished_at': status == 'running' || status == 'pending'
      ? null
      : '2026-05-14T10:02:00Z',
  'created_at': '2026-05-14T10:00:00Z',
};

/// A `categorization` run event: [done] rows judged out of [total].
RunEvent categorizationEvent(
  RunEventType type, {
  String runId = categorizationRunId,
  int done = 0,
  int total = 213,
  int assigned = 0,
  int deferred = 0,
  int failed = 0,
  String? errorMessage,
}) => RunEvent(
  runId: runId,
  kind: 'categorization',
  type: type,
  done: done,
  total: total,
  counts: {'assigned': assigned, 'deferred': deferred, 'failed': failed},
  errorMessage: errorMessage,
  occurredAt: DateTime.utc(2026, 5, 14, 10),
);

/// The `/categorization/runs` endpoints over one run held in [run]: a start
/// answers it `running` from scratch, a read answers it as it stands, and a
/// cancel marks it `cancelled`. A test moves the run on with [settle].
class CategorizationApi {
  CategorizationApi(this.api, {int total = 213})
    : run = categorizationRunJson(total: total) {
    api.on('POST', '/categorization/runs', (_) => run);
    api.on('GET', '/categorization/runs/:id', (_) => run);
    api.on('POST', '/categorization/runs/:id/cancel', (_) {
      run = {...run, 'status': 'cancelled'};
      return run;
    });
  }

  final FakeApi api;

  /// The run as the backend holds it.
  Map<String, dynamic> run;

  /// The backend's row moves on to [status] with these tallies.
  void settle({
    required String status,
    int? processed,
    int assigned = 0,
    int deferred = 0,
    int failed = 0,
    String? errorMessage,
  }) => run = categorizationRunJson(
    status: status,
    total: run['total_count'] as int,
    processed: processed ?? run['total_count'] as int,
    assigned: assigned,
    deferred: deferred,
    failed: failed,
    errorMessage: errorMessage,
  );

  /// The cancel requests sent for the run.
  int get cancelCalls =>
      api.callsTo('POST', '/categorization/runs/:id/cancel').length;
}
