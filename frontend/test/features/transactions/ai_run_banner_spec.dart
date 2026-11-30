import 'dart:async';

import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/core/runs/run_event.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/review_queue.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
import '../../support/pack_import_runs.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'BNP Paribas',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

Transaction _row(
  String id, {
  String label = 'CB NOVATECH SAS 12/05',
  String merchant = 'Novatech',
}) => Transaction(
  id: id,
  accountId: 'a1',
  bookedDate: DateTime(2026, 5, 12),
  valueDate: null,
  amountMinor: -4990,
  currency: 'EUR',
  descriptionRaw: label,
  descriptionClean: merchant,
  memo: null,
  merchant: merchant,
  category: null,
  categorizationSource: CategorizationSource.uncategorized,
  categorizationConfidence: null,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-$id',
  createdAt: DateTime.utc(2026, 5, 12),
  updatedAt: DateTime.utc(2026, 5, 12),
);

/// A categorization run as `/categorization/runs` sends it.
Map<String, dynamic> _run({
  required String status,
  int total = 213,
  int processed = 84,
  int assigned = 61,
  int deferred = 23,
  int failed = 0,
}) => {
  'id': 'run-1',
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
  'error_message': null,
  'started_at': '2026-05-14T10:00:00Z',
  'finished_at': null,
  'created_at': '2026-05-14T10:00:00Z',
};

/// The review queue over two rows, AI on unless [aiEnabled] is false. A run
/// starts `running`; once its socket resyncs, the backend reads it [ended].
FakeApi _api({bool aiEnabled = true, Map<String, dynamic>? ended}) {
  final api = FakeApi()
    ..reply('POST', '/categorization/runs', _run(status: 'running'))
    ..reply(
      'GET',
      '/categorization/runs/run-1',
      ended ?? _run(status: 'running'),
    );
  TransactionsApi(api, items: [_row('t1'), _row('t2')]);
  AccountsApi(api, accounts: [_account]);
  serveSettings(api, aiEnabled: aiEnabled);
  return api;
}

class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}

/// [updates] is what the run's socket says; by default its first snapshot
/// does not know the run.
Widget _wrap(
  FakeApi api, {
  Locale locale = const Locale('fr'),
  Stream<RunUpdate>? updates,
}) {
  final progress = MockRunProgressClient();
  when(() => progress.watch(any())).thenAnswer(
    (_) => updates ?? Stream<RunUpdate>.value(const RunResync(null)),
  );
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      runProgressClientProvider.overrideWithValue(progress),
      transactionFiltersProvider.overrideWith(_ReviewFilters.new),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: ReviewQueue()),
    ),
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _startRun(WidgetTester tester, FakeApi api) async {
  _useDesktopSurface(tester);
  await tester.pumpWidget(_wrap(api));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('reviewQueueRunButton')));
  // A run still going spins for as long as it runs: pump frames, not settle.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('the start action asks for a run over the whole queue', (
    tester,
  ) async {
    final api = _api();
    await _startRun(tester, api);

    // No account picked: nothing to widen.
    expect(api.lastBody('POST', '/categorization/runs'), {
      'account_id': null,
      'scope': 'pending',
    });
  });

  testWidgets('a partial run reports what it could not analyse, dismissibly', (
    tester,
  ) async {
    await _startRun(
      tester,
      _api(ended: _run(status: 'partial', processed: 213, failed: 12)),
    );

    expect(
      find.text(
        'Catégorisation terminée. 12 opérations n’ont pas pu être analysées.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('aiRunBannerAction')), findsOneWidget);
    // A report, not a wall: the queue is right there underneath it.
    expect(find.byKey(const Key('reviewQueueList')), findsOneWidget);

    await tester.tap(find.byKey(const Key('inlineBannerDismiss')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('aiRunPartialBanner')), findsNothing);
  });

  testWidgets('a failed run reports plainly and blocks nothing', (
    tester,
  ) async {
    await _startRun(
      tester,
      _api(ended: _run(status: 'failed', processed: 0, assigned: 0)),
    );

    expect(find.byKey(const Key('aiRunFailedBanner')), findsOneWidget);
    expect(
      find.text("La catégorisation n’a pas pu s’exécuter."),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reviewQueueList')), findsOneWidget);
  });

  testWidgets('a run reporting many batches reloads the queue a few times, '
      'and shows its final state once done', (tester) async {
    _useDesktopSurface(tester);
    final api = _api(ended: _run(status: 'success', total: 20, processed: 20))
      ..reply(
        'POST',
        '/categorization/runs',
        _run(
          status: 'running',
          total: 20,
          processed: 0,
          assigned: 0,
          deferred: 0,
        ),
      );
    serveTransactions(api, [
      _row('t1'),
      _row('t2', label: 'CB BOULANGERIE LUNE', merchant: 'Boulangerie Lune'),
    ]);
    final socket = StreamController<RunUpdate>();
    addTearDown(socket.close);
    RunEvent event(RunEventType type, int done) => RunEvent(
      runId: 'run-1',
      kind: 'categorization',
      type: type,
      done: done,
      total: 20,
      counts: {'assigned': done},
      occurredAt: DateTime.utc(2026, 5, 14, 10),
    );

    await tester.pumpWidget(_wrap(api, updates: socket.stream));
    await tester.pumpAndSettle();
    final before = api.callsTo('GET', '/transactions').length;

    await tester.tap(find.byKey(const Key('reviewQueueRunButton')));
    await tester.pump();
    // Twenty batches land over four seconds; the last one settles the
    // Novatech row.
    for (var done = 1; done <= 20; done++) {
      socket.add(RunEventUpdate(event(RunEventType.progress, done)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    serveTransactions(api, [
      _row('t2', label: 'CB BOULANGERIE LUNE', merchant: 'Boulangerie Lune'),
    ]);
    socket.add(RunEventUpdate(event(RunEventType.finished, 20)));
    await tester.pumpAndSettle();

    // A reload per batch would be twenty-one: one per two seconds of run,
    // plus the final one.
    final reloads = api.callsTo('GET', '/transactions').length - before;
    expect(reloads, lessThanOrEqualTo(5));
    expect(find.text('CB NOVATECH SAS 12/05'), findsNothing);
    expect(find.text('CB BOULANGERIE LUNE'), findsOneWidget);
  });

  testWidgets('with AI off there is no run control at all', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(_api(aiEnabled: false)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('reviewQueueRunButton')), findsNothing);
  });
}
