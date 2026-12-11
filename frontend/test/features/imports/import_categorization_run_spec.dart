import 'dart:async';
import 'dart:convert';

import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/runs/run_event.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/categorization/application/run_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/imports/application/imports_controller.dart';
import 'package:bastide/features/imports/domain/import_batch.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/accounts_api.dart';
import '../../support/auth_api.dart';
import '../../support/fake_api.dart';
import '../../support/fake_backend.dart';
import '../../support/fake_ui_preferences.dart';
import '../../support/imports_api.dart';
import '../../support/pack_import_runs.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';

// With local AI on, an import starts a categorization run in the background.
// The app follows it like a run the user started: the review tab shows its
// banner, and the badge and the queue move as it files rows.

/// Hands the panel a fixed file instead of opening the native dialog.
class _Picker extends ImportFilePicker {
  _Picker(this.file);

  final PickedImportFile file;

  @override
  Future<PickedImportFile?> pick() async => file;
}

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'Boursorama',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

Transaction _row(String id, String label) => Transaction(
  id: id,
  accountId: 'a1',
  bookedDate: DateTime(2026, 1, 9),
  valueDate: null,
  amountMinor: -1250,
  currency: 'EUR',
  descriptionRaw: label,
  descriptionClean: label,
  memo: null,
  merchant: null,
  category: null,
  categorizationSource: CategorizationSource.uncategorized,
  categorizationConfidence: null,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-$id',
  createdAt: DateTime.utc(2026, 2, 1),
  updatedAt: DateTime.utc(2026, 2, 1),
);

final _ofxBytes = utf8.encode('''
<OFX>
<SIGNONMSGSRSV1><SONRS><FI><ORG>BOURSORAMA BANQUE
</FI></SONRS></SIGNONMSGSRSV1>
<BANKMSGSRSV1><STMTTRNRS><STMTRS>
<CURDEF>EUR
<BANKACCTFROM>
<BANKID>40618
<ACCTID>0001234567
<ACCTTYPE>CHECKING
</BANKACCTFROM>
</STMTRS></STMTTRNRS></BANKMSGSRSV1>
</OFX>
''');

const _statement = '0001234567';

final _batch = ImportBatch(
  id: 'b1',
  accountId: 'a1',
  sourceFormat: ImportFormat.ofx,
  fileName: 'releve.ofx',
  fileHash: 'hash-1',
  periodStart: DateTime(2026, 1, 1),
  periodEnd: DateTime(2026, 1, 31),
  transactionCount: 2,
  newCount: 2,
  duplicateCount: 0,
  status: ImportStatus.success,
  errorMessage: null,
  balanceMismatchMinor: null,
  balanceMismatchAsOf: null,
  importedAt: DateTime(2026, 2, 1, 9, 30),
  categorizationRunId: 'run-7',
);

Map<String, dynamic> _run(String status, {int processed = 0}) => {
  'id': 'run-7',
  'account_id': 'a1',
  'import_batch_id': 'b1',
  'trigger': 'import',
  'status': status,
  'model_tag': 'gemma-4-e4b',
  'total_count': 2,
  'processed_count': processed,
  'assigned_count': processed,
  'deferred_count': 0,
  'failed_count': 0,
  'error_message': null,
  'started_at': '2026-02-01T09:30:00Z',
  'finished_at': status == 'running' ? null : '2026-02-01T09:31:00Z',
  'created_at': '2026-02-01T09:30:00Z',
};

RunEvent _event(RunEventType type, int done) => RunEvent(
  runId: 'run-7',
  kind: 'categorization',
  type: type,
  done: done,
  total: 2,
  counts: {'assigned': done, 'deferred': 0},
  occurredAt: DateTime.utc(2026, 2, 1, 9, 30),
);

/// A run in flight spins for as long as it runs: pump frames, not settle.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

String? _badge(WidgetTester tester) {
  final count = find.byKey(const Key('sidebarReviewCount'));
  return count.evaluate().isEmpty ? null : tester.widget<Text>(count).data;
}

void main() {
  testWidgets('an import with AI on shows the run banner and the badge drops '
      'as the run files rows', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = FakeApi();
    final tokens = serveSignedInApp(api, _user);
    AccountsApi(api, accounts: [_account]);
    final ledger = TransactionsApi(api);
    ImportsApi(api, importResult: _batch);
    // The import lands two rows no rule files.
    api.on('POST', '/imports', (_) {
      ledger.items.addAll([
        transactionJson(_row('t1', 'CB CAFE DU PORT')),
        transactionJson(_row('t2', 'CB LIBRAIRIE ALBE')),
      ]);
      return importBatchJson(_batch);
    });
    api.reply('GET', '/categorization/runs/run-7', _run('running'));
    serveSettings(api, aiEnabled: true);

    final socket = StreamController<RunUpdate>();
    addTearDown(socket.close);
    final progress = MockRunProgressClient();
    when(() => progress.watch(any())).thenAnswer((_) => socket.stream);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendControllerProvider.overrideWith(ReadyBackendController.new),
          apiClientProvider.overrideWithValue(api),
          tokenStoreProvider.overrideWithValue(tokens),
          uiPreferencesStoreProvider.overrideWithValue(
            FakeUiPreferencesStore(),
          ),
          runProgressClientProvider.overrideWithValue(progress),
          importFilePickerProvider.overrideWithValue(
            _Picker(PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes)),
          ),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(_badge(tester), isNull);

    await tester.tap(find.byKey(const Key('nav/imports')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('importDropZone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('importSubmitButton-$_statement')));
    await _frames(tester);

    expect(api.callsTo('GET', '/categorization/runs/run-7'), hasLength(1));
    expect(_badge(tester), '2');

    // The run files the first row while the user is still on the imports
    // panel: the badge follows without any other action.
    ledger.items[0]['needs_review'] = false;
    socket.add(RunEventUpdate(_event(RunEventType.progress, 1)));
    // Batches reload labels at most every couple of seconds.
    await tester.pump(RunController.progressReloadInterval);
    await _frames(tester);
    expect(_badge(tester), '1');

    await tester.tap(find.byKey(const Key('nav/transactions')));
    await _frames(tester);
    await tester.tap(find.byKey(const Key('appTab-1')));
    await _frames(tester);
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);
    expect(find.byKey(const Key('reviewRow-t1')), findsNothing);
    expect(find.byKey(const Key('reviewRow-t2')), findsOneWidget);

    // The last batch: one final reload empties the queue and the badge.
    ledger.items[1]['needs_review'] = false;
    api.reply(
      'GET',
      '/categorization/runs/run-7',
      _run('success', processed: 2),
    );
    socket.add(RunEventUpdate(_event(RunEventType.finished, 2)));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    expect(find.byKey(const Key('reviewQueueEmpty')), findsOneWidget);
    expect(_badge(tester), isNull);
  });
}
