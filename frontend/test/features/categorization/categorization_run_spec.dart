import 'dart:async';

import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/runs/run_event.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/domain/account.dart';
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

// A categorization run seen from where the user drives it: the review queue's
// « Catégoriser avec l'IA », the banner that follows the run, its « Annuler ».

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'Banque Exemple',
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
  bookedDate: DateTime(2026, 3, 9),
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
  createdAt: DateTime.utc(2026, 3, 9),
  updatedAt: DateTime.utc(2026, 3, 9),
);

final _rows = [_row('t1', 'CB CAFE DU PORT'), _row('t2', 'CB LIBRAIRIE ALBE')];

/// A categorization run as `/categorization/runs` sends it.
Map<String, dynamic> _run(
  String status, {
  int total = 40,
  int processed = 0,
  int assigned = 0,
  int deferred = 0,
  int failed = 0,
  String? error,
}) => {
  'id': 'run-7',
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
  'error_message': error,
  'started_at': '2026-03-10T08:00:00Z',
  'finished_at': status == 'running' ? null : '2026-03-10T08:01:00Z',
  'created_at': '2026-03-10T08:00:00Z',
};

RunEvent _event(
  RunEventType type, {
  int done = 0,
  int assigned = 0,
  int deferred = 0,
}) => RunEvent(
  runId: 'run-7',
  kind: 'categorization',
  type: type,
  done: done,
  total: 40,
  counts: {'assigned': assigned, 'deferred': deferred},
  occurredAt: DateTime.utc(2026, 3, 10, 8),
);

/// The review queue over two rows, with local AI on and answering.
FakeApi _api() {
  final api = FakeApi()
    ..reply('POST', '/categorization/runs', _run('running'))
    ..reply('GET', '/categorization/runs/run-7', _run('running'));
  TransactionsApi(api, items: _rows);
  AccountsApi(api, accounts: [_account]);
  serveSettings(api, aiEnabled: true);
  return api;
}

class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}

Widget _wrap(
  FakeApi api,
  Stream<RunUpdate> socket, {
  Locale locale = const Locale('fr'),
}) {
  final progress = MockRunProgressClient();
  when(() => progress.watch(any())).thenAnswer((_) => socket);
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

/// Opens the queue and starts a run whose progress [socket] reports.
Future<void> _start(
  WidgetTester tester,
  FakeApi api,
  StreamController<RunUpdate> socket, {
  Locale locale = const Locale('fr'),
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(api, socket.stream, locale: locale));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('reviewQueueRunButton')));
  await _frames(tester);
}

/// A run in flight spins for as long as it runs: pump frames, not settle.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

StreamController<RunUpdate> _socket() {
  final socket = StreamController<RunUpdate>();
  addTearDown(socket.close);
  return socket;
}

void main() {
  testWidgets('a started run shows its progress, then gives the queue back '
      'once it finishes', (tester) async {
    final api = _api();
    final socket = _socket();
    await _start(tester, api, socket);

    expect(api.callsTo('POST', '/categorization/runs'), hasLength(1));
    // The banner replaces the start action while the run classifies.
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);
    expect(find.byKey(const Key('reviewQueueRunButton')), findsNothing);

    socket.add(
      RunEventUpdate(
        _event(RunEventType.progress, done: 12, assigned: 9, deferred: 3),
      ),
    );
    await _frames(tester);

    expect(
      find.textContaining('Catégorisation en cours : 12 sur 40 opérations'),
      findsOneWidget,
    );
    expect(find.textContaining('9 classées · 3 à vérifier'), findsOneWidget);
    // Non-blocking: the queue stays right there under the banner.
    expect(find.byKey(const Key('reviewQueueList')), findsOneWidget);

    api.reply(
      'GET',
      '/categorization/runs/run-7',
      _run('success', processed: 40, assigned: 31, deferred: 9),
    );
    socket.add(
      RunEventUpdate(
        _event(RunEventType.finished, done: 40, assigned: 31, deferred: 9),
      ),
    );
    await tester.pumpAndSettle();

    // A run that did what it was asked needs no announcement.
    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    expect(find.byKey(const Key('aiRunPartialBanner')), findsNothing);
    expect(find.byKey(const Key('aiRunFailedBanner')), findsNothing);
    expect(find.byKey(const Key('reviewQueueRunButton')), findsOneWidget);
  });

  testWidgets('« Annuler » stops the run and says nothing more', (
    tester,
  ) async {
    final api = _api()
      ..reply(
        'POST',
        '/categorization/runs/run-7/cancel',
        _run('cancelled', processed: 12, assigned: 9, deferred: 3),
      );
    final socket = _socket();
    await _start(tester, api, socket);

    await tester.tap(find.byKey(const Key('aiRunBannerCancel')));
    await tester.pumpAndSettle();

    expect(
      api.callsTo('POST', '/categorization/runs/run-7/cancel'),
      hasLength(1),
    );
    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    // The user stopped it themselves: no outcome banner, the start is back.
    expect(find.byKey(const Key('aiRunFailedBanner')), findsNothing);
    expect(find.byKey(const Key('reviewQueueRunButton')), findsOneWidget);
  });

  testWidgets('a run that fails part-way reports it plainly', (tester) async {
    final api = _api();
    final socket = _socket();
    await _start(tester, api, socket);

    api.reply(
      'GET',
      '/categorization/runs/run-7',
      _run('failed', error: 'runtime unreachable'),
    );
    socket.add(RunEventUpdate(_event(RunEventType.failed)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    expect(
      find.text('La catégorisation n’a pas pu s’exécuter.'),
      findsOneWidget,
    );
    // The backend's own message is for the logs, not the user.
    expect(find.textContaining('runtime unreachable'), findsNothing);
    expect(find.byKey(const Key('reviewQueueList')), findsOneWidget);
  });

  testWidgets('a run that cannot start says so, and the start can be retried', (
    tester,
  ) async {
    final api = _api()..fail('POST', '/categorization/runs');
    final socket = _socket();
    await _start(tester, api, socket);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('reviewRunError')), findsOneWidget);
    expect(
      find.text('Impossible de lancer la catégorisation pour le moment.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('aiRunBanner')), findsNothing);

    api.reply('POST', '/categorization/runs', _run('running'));
    await tester.tap(find.byKey(const Key('reviewQueueRunButton')));
    await _frames(tester);

    expect(api.callsTo('POST', '/categorization/runs'), hasLength(2));
    expect(find.byKey(const Key('reviewRunError')), findsNothing);
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);
  });

  testWidgets('renders a run under en with no leftover French', (tester) async {
    final api = _api();
    final socket = _socket();
    await _start(tester, api, socket, locale: const Locale('en'));

    socket.add(
      RunEventUpdate(
        _event(RunEventType.progress, done: 12, assigned: 9, deferred: 3),
      ),
    );
    await _frames(tester);

    expect(
      find.textContaining('Categorizing: 12 of 40 operations'),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
  });
}
