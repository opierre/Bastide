import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/imports/domain/import_batch.dart';

import 'fake_api.dart';

/// An [ImportBatch] as `/imports` sends it.
Map<String, dynamic> importBatchJson(ImportBatch batch) => {
  'id': batch.id,
  'account_id': batch.accountId,
  'source_format': batch.sourceFormat.name,
  'file_name': batch.fileName,
  'file_hash': batch.fileHash,
  'period_start': wireDay(batch.periodStart),
  'period_end': wireDay(batch.periodEnd),
  'transaction_count': batch.transactionCount,
  'new_count': batch.newCount,
  'duplicate_count': batch.duplicateCount,
  'status': batch.status.name,
  'error_message': batch.errorMessage,
  'balance_mismatch_minor': batch.balanceMismatchMinor,
  'balance_mismatch_as_of': wireDay(batch.balanceMismatchAsOf),
  'imported_at': batch.importedAt.toIso8601String(),
  'categorization_run_id': batch.categorizationRunId,
};

/// A one-row OFX import into [accountId] that landed: what a panel reloading
/// on `DataChange.ledger` needs to see happen.
ImportBatch landedImport({String accountId = 'a1'}) => ImportBatch(
  id: 'b1',
  accountId: accountId,
  sourceFormat: ImportFormat.ofx,
  fileName: 'releve.ofx',
  fileHash: 'hash-1',
  periodStart: DateTime(2026, 5, 1),
  periodEnd: DateTime(2026, 5, 31),
  transactionCount: 1,
  newCount: 1,
  duplicateCount: 0,
  status: ImportStatus.success,
  errorMessage: null,
  balanceMismatchMinor: null,
  balanceMismatchAsOf: null,
  importedAt: DateTime(2026, 6, 1, 9, 30),
);

/// The `/imports` endpoints: the history, and an upload that answers
/// [importResult] (or the next of [importResults]) and joins the history.
/// The uploads numbered in [failingImports] (from 0) throw the error envelope
/// instead, still taking their turn in [importResults].
class ImportsApi {
  ImportsApi(
    this.api, {
    List<ImportBatch> batches = const [],
    ImportBatch? importResult,
    List<ImportBatch> importResults = const [],
    bool failImport = false,
    Set<int> failingImports = const {},
  }) : history = [for (final batch in batches) importBatchJson(batch)] {
    api.on('GET', '/imports', (_) => history);
    api.on('POST', '/imports', (_) {
      final index = api.callsTo('POST', '/imports').length - 1;
      if (failingImports.contains(index)) {
        throw const ApiFailure(code: 'INTERNAL_ERROR', message: 'boom');
      }
      final batch = importResult ?? importResults[index];
      final json = importBatchJson(batch);
      history.insert(0, json);
      return json;
    });
    if (failImport) api.fail('POST', '/imports');
  }

  final FakeApi api;

  /// The history as the backend holds it, newest first.
  final List<Map<String, dynamic>> history;

  /// Every upload: the account, the file and the statement it named.
  List<({String accountId, String fileName, String? statement})>
  get importCalls => [
    for (final call in api.callsTo('POST', '/imports'))
      (
        accountId: call.fields!['account_id']!,
        fileName: call.fields!['file']!,
        statement: call.fields!['statement'],
      ),
  ];
}
