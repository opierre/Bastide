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
import '../../support/categorization_api.dart';
import '../../support/fake_api.dart';
import '../../support/pack_import_runs.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';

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

Transaction _row(String id, {required String label, required int amount}) =>
    Transaction(
      id: id,
      accountId: 'a1',
      bookedDate: DateTime(2026, 5, 12),
      valueDate: null,
      amountMinor: amount,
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
      createdAt: DateTime.utc(2026, 5, 12),
      updatedAt: DateTime.utc(2026, 5, 12),
    );

final _cafe = _row('t1', label: 'CB CAFE DU PORT 12/05', amount: -420);
final _bakery = _row('t2', label: 'CB BOULANGERIE LUNE', amount: -315);

/// The review queue over two rows with local AI on and answering.
({FakeApi api, CategorizationApi runs}) _backend() {
  final api = FakeApi();
  TransactionsApi(api, items: [_cafe, _bakery]);
  AccountsApi(api, accounts: [_account]);
  serveSettings(api, aiEnabled: true);
  return (api: api, runs: CategorizationApi(api));
}

class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}

/// [socket] is what the run's progress socket says; left out, its first
/// snapshot does not know the run, so the app reads it over REST.
Widget _wrap(
  FakeApi api, {
  Stream<RunUpdate>? socket,
  Locale locale = const Locale('fr'),
}) {
  final progress = MockRunProgressClient();
  when(
    () => progress.watch(any()),
  ).thenAnswer((_) => socket ?? Stream<RunUpdate>.value(const RunResync(null)));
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

/// A run in flight spins for as long as it runs: pump frames, never settle.
Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tapRun(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('reviewQueueRunButton')));
  await _pumpFrames(tester);
}

/// Lets the coalesced queue reloads run out, so no timer outlives the test.
Future<void> _settleTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a started run shows its progress, then hands the queue back '
      'once finished', (tester) async {
    _useDesktopSurface(tester);
    final (:api, :runs) = _backend();
    final socket = StreamController<RunUpdate>();
    addTearDown(socket.close);
    await tester.pumpWidget(_wrap(api, socket: socket.stream));
    await tester.pumpAndSettle();

    await _tapRun(tester);
    expect(api.callsTo('POST', '/categorization/runs'), hasLength(1));
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);
    // The start action gives way to the run's banner.
    expect(find.byKey(const Key('reviewQueueRunButton')), findsNothing);

    socket
      ..add(RunEventUpdate(categorizationEvent(RunEventType.started)))
      ..add(
        RunEventUpdate(
          categorizationEvent(
            RunEventType.progress,
            done: 84,
            assigned: 61,
            deferred: 23,
          ),
        ),
      );
    await _pumpFrames(tester);

    expect(find.textContaining('84 sur 213 opérations'), findsOneWidget);
    expect(find.textContaining('61 classées · 23 à vérifier'), findsOneWidget);
    // Non-blocking: the queue stays right there under the banner.
    expect(find.byKey(const Key('reviewQueueList')), findsOneWidget);

    // The run settled the café row and deferred the bakery.
    runs.settle(status: 'success', assigned: 190, deferred: 23);
    serveTransactions(api, [_bakery]);
    socket.add(
      RunEventUpdate(
        categorizationEvent(
          RunEventType.finished,
          done: 213,
          assigned: 190,
          deferred: 23,
        ),
      ),
    );
    await _settleTimers(tester);

    // A run that did what it was asked needs no announcement: the banner
    // leaves, the start action comes back, and the settled row is gone.
    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    expect(find.byKey(const Key('aiRunPartialBanner')), findsNothing);
    expect(find.byKey(const Key('aiRunFailedBanner')), findsNothing);
    expect(find.byKey(const Key('reviewQueueRunButton')), findsOneWidget);
    expect(find.text('CB CAFE DU PORT 12/05'), findsNothing);
    expect(find.text('CB BOULANGERIE LUNE'), findsOneWidget);
  });

  testWidgets('« Annuler » stops the run and brings the start action back', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final (:api, :runs) = _backend();
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _tapRun(tester);
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('aiRunBannerCancel')));
    await tester.pumpAndSettle();

    expect(runs.cancelCalls, 1);
    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    // The user stopped it themselves: no outcome banner, no error.
    expect(find.byKey(const Key('aiRunFailedBanner')), findsNothing);
    expect(find.byKey(const Key('reviewRunError')), findsNothing);
    expect(find.byKey(const Key('reviewQueueRunButton')), findsOneWidget);
    expect(find.text('CB CAFE DU PORT 12/05'), findsOneWidget);
  });

  testWidgets('a run failing midway says so, and can be dismissed and '
      'started again', (tester) async {
    _useDesktopSurface(tester);
    final (:api, :runs) = _backend();
    final socket = StreamController<RunUpdate>();
    addTearDown(socket.close);
    await tester.pumpWidget(_wrap(api, socket: socket.stream));
    await tester.pumpAndSettle();
    await _tapRun(tester);

    runs.settle(
      status: 'failed',
      processed: 0,
      errorMessage: 'inference runtime unreachable',
    );
    socket.add(
      RunEventUpdate(
        categorizationEvent(
          RunEventType.failed,
          errorMessage: 'inference runtime unreachable',
        ),
      ),
    );
    await _settleTimers(tester);

    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    expect(find.byKey(const Key('aiRunFailedBanner')), findsOneWidget);
    expect(
      find.text("La catégorisation n’a pas pu s’exécuter."),
      findsOneWidget,
    );
    // A report, not a wall: the rows are still there to review by hand.
    expect(find.text('CB CAFE DU PORT 12/05'), findsOneWidget);

    await tester.tap(find.byKey(const Key('inlineBannerDismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('aiRunFailedBanner')), findsNothing);

    runs.settle(status: 'running', processed: 0);
    await _tapRun(tester);
    expect(api.callsTo('POST', '/categorization/runs'), hasLength(2));
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);
  });

  testWidgets('a run that cannot start says so, and the retry starts it', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final (:api, runs: _) = _backend();
    api.fail('POST', '/categorization/runs');
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reviewQueueRunButton')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('reviewRunError')), findsOneWidget);
    expect(
      find.text('Impossible de lancer la catégorisation pour le moment.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('aiRunBanner')), findsNothing);
    expect(find.byKey(const Key('reviewQueueList')), findsOneWidget);

    api.reply(
      'POST',
      '/categorization/runs',
      categorizationRunJson(status: 'running'),
    );
    await _tapRun(tester);

    expect(find.byKey(const Key('reviewRunError')), findsNothing);
    expect(find.byKey(const Key('aiRunBanner')), findsOneWidget);
  });

  testWidgets('a run in progress renders under en', (tester) async {
    _useDesktopSurface(tester);
    final (:api, runs: _) = _backend();
    final socket = StreamController<RunUpdate>();
    addTearDown(socket.close);
    await tester.pumpWidget(
      _wrap(api, socket: socket.stream, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Categorize with AI'), findsOneWidget);

    await _tapRun(tester);
    socket.add(
      RunEventUpdate(
        categorizationEvent(
          RunEventType.progress,
          done: 84,
          assigned: 61,
          deferred: 23,
        ),
      ),
    );
    await _pumpFrames(tester);

    expect(find.textContaining('84 of 213 operations'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });
}
