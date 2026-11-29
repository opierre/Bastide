import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';

import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/core/widgets/status_text.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/data/recurring_repository.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/domain/series_preview.dart';
import 'package:bastide/features/recurring/presentation/mark_recurring_dialog.dart';
import 'package:bastide/features/recurring/presentation/subscriptions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/recurring_fixtures.dart';

class MockRecurringRepository extends Mock implements RecurringRepository {}

PreviewTransaction _transaction(String id, int day, {int amount = -999}) =>
    PreviewTransaction(
      id: id,
      bookedDate: DateTime(2026, day, 15),
      amountMinor: amount,
      currency: 'EUR',
      label: 'STREAMCO',
    );

SeriesPreview _preview(
  PreviewConfidence confidence, {
  List<PreviewReason> reasons = const [PreviewReason.occurrences],
  Cadence cadence = Cadence.monthly,
}) => SeriesPreview(
  confidence: confidence,
  reasons: reasons,
  cadence: cadence,
  label: 'STREAMCO',
  expectedAmountMinor: -999,
  currency: 'EUR',
  accountId: 'a1',
  transactions: [
    _transaction('t1', 1),
    _transaction('t2', 2),
    _transaction('t3', 3),
  ],
);

/// Pumps a button that opens the dialog, so its pop and the follow-up
/// navigation run the way they do from a transaction row.
Future<ProviderContainer> _open(
  WidgetTester tester, {
  required MockRecurringRepository repository,
  FakeSubscriptionsController? controller,
  Locale locale = const Locale('fr'),
  bool settle = true,
}) async {
  final container = ProviderContainer(
    // Riverpod's automatic retry would hide the failed-preview state.
    retry: (_, _) => null,
    overrides: [
      recurringRepositoryProvider.overrideWithValue(repository),
      subscriptionsControllerProvider.overrideWith(
        () => controller ?? FakeSubscriptionsController(),
      ),
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              key: const Key('open'),
              onPressed: () =>
                  showMarkRecurringDialog(context, ref, transactionId: 't3'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: SubscriptionsScreen.path,
        builder: (context, _) => const Scaffold(body: Text('subscriptions')),
      ),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        locale: locale,
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // The loading silhouette pulses for as long as the preview runs.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }
  return container;
}

void main() {
  late MockRecurringRepository repository;

  setUp(() {
    repository = MockRecurringRepository();
  });

  testWidgets('a high-confidence preview lists every match, all ticked', (
    tester,
  ) async {
    when(() => repository.preview('t3')).thenAnswer(
      (_) async => Proposal(
        _preview(
          PreviewConfidence.high,
          reasons: const [
            PreviewReason.occurrences,
            PreviewReason.cadenceMonthly,
            PreviewReason.amountStable,
          ],
        ),
      ),
    );

    await _open(tester, repository: repository);

    expect(
      find.text(
        'Voici les opérations que Bastide regrouperait. '
        'Décochez celles qui n’en font pas partie.',
      ),
      findsOneWidget,
    );
    expect(find.text('Confiance élevée'), findsOneWidget);
    // The reasons, said once on one line.
    expect(
      find.text(
        '3 opérations trouvées · Rythme mensuel reconnu · Montant stable',
      ),
      findsOneWidget,
    );
    expect(find.text('Mensuel'), findsOneWidget);
    // The expected amount reads unsigned, as the panel prints a price.
    expect(find.text('9,99\u00a0€'), findsOneWidget);
    // A day never parts from its month: the dates carry no-break spaces.
    final summary = tester.widget<Text>(
      find.byKey(const Key('markRecurringSummary')),
    );
    expect(
      summary.data!.replaceAll(' ', ' '),
      '3 opérations cochées · du 15 janv. 2026 au 15 mars 2026',
    );
    expect(find.byType(InlineBanner), findsNothing);
  });

  testWidgets('a low-confidence preview warns but still lets the user save', (
    tester,
  ) async {
    when(() => repository.preview('t3')).thenAnswer(
      (_) async => Proposal(
        _preview(
          PreviewConfidence.low,
          reasons: const [PreviewReason.occurrences, PreviewReason.noRhythm],
          cadence: Cadence.irregular,
        ),
      ),
    );
    final controller = FakeSubscriptionsController();

    await _open(tester, repository: repository, controller: controller);

    expect(find.text('Confiance faible'), findsOneWidget);
    // Low confidence is said in the status text alone: no banner repeats it.
    final status = tester.widget<StatusText>(
      find.byKey(const Key('markRecurringConfidence')),
    );
    expect(status.tone, StatusTone.warning);
    expect(find.byType(InlineBanner), findsNothing);
    expect(find.text('Irrégulier'), findsOneWidget);

    await tester.tap(find.byKey(const Key('markRecurringSave')));
    await tester.pumpAndSettle();

    expect(controller.createCalls.single.cadence, Cadence.irregular);
    expect(find.byType(MarkRecurringDialog), findsNothing);
  });

  testWidgets('saving links only the ticked transactions', (tester) async {
    when(
      () => repository.preview('t3'),
    ).thenAnswer((_) async => Proposal(_preview(PreviewConfidence.high)));
    final controller = FakeSubscriptionsController();

    await _open(tester, repository: repository, controller: controller);
    await tester.tap(find.byKey(const Key('markRecurringTick-t2')));
    await tester.pumpAndSettle();

    expect(find.textContaining('2 opérations cochées'), findsOneWidget);

    await tester.tap(find.byKey(const Key('markRecurringSave')));
    await tester.pumpAndSettle();

    expect(controller.createTransactionIds.single, ['t1', 't3']);
    final created = controller.createCalls.single;
    expect(created.label, 'STREAMCO');
    expect(created.accountId, 'a1');
    expect(created.expectedAmountMinor, -999);
  });

  testWidgets('a failed save stays open with the reason inline', (
    tester,
  ) async {
    when(
      () => repository.preview('t3'),
    ).thenAnswer((_) async => Proposal(_preview(PreviewConfidence.high)));
    final controller = FakeSubscriptionsController()
      ..errorOnCreate = const ApiFailure(
        code: 'RECURRING_TRANSACTION_LINKED',
        message: 'linked',
      );

    await _open(tester, repository: repository, controller: controller);
    await tester.tap(find.byKey(const Key('markRecurringSave')));
    await tester.pumpAndSettle();

    expect(
      find.text('Certaines opérations appartiennent déjà à une série.'),
      findsOneWidget,
    );
    expect(find.byType(MarkRecurringDialog), findsOneWidget);
  });

  testWidgets('a transaction already in a series opens that series', (
    tester,
  ) async {
    when(
      () => repository.preview('t3'),
    ).thenAnswer((_) async => AlreadyInSeries(testSeries(id: 's9')));

    final container = await _open(tester, repository: repository);

    expect(find.byType(MarkRecurringDialog), findsNothing);
    expect(find.text('subscriptions'), findsOneWidget);
    expect(container.read(selectedSeriesProvider), 's9');
  });

  testWidgets('a merchant already tracked offers to add the missing charges', (
    tester,
  ) async {
    when(() => repository.preview('t3')).thenAnswer(
      (_) async => AlreadyInSeries(
        testSeries(id: 's9', label: 'Streamco'),
        addable: [_transaction('t2', 2), _transaction('t3', 3)],
      ),
    );
    final controller = FakeSubscriptionsController();

    await _open(tester, repository: repository, controller: controller);

    expect(find.byKey(const Key('markRecurringExisting')), findsOneWidget);
    expect(
      find.text(
        'Cette dépense correspond à « Streamco », déjà suivi dans vos '
        'abonnements. Cochez les opérations à y ajouter.',
      ),
      findsOneWidget,
    );
    // The series is a link in the body, not a footer action.
    expect(find.text('Voir la série « Streamco »'), findsOneWidget);

    await tester.tap(find.byKey(const Key('markRecurringTick-t2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter à cette série'));
    await tester.pumpAndSettle();

    final (seriesId, ids) = controller.attachCalls.single;
    expect(seriesId, 's9');
    expect(ids, ['t3']);
    expect(controller.createCalls, isEmpty);
    expect(find.byType(MarkRecurringDialog), findsNothing);
  });

  group('add to an existing series', () {
    setUp(() {
      when(
        () => repository.preview('t3'),
      ).thenAnswer((_) async => Proposal(_preview(PreviewConfidence.medium)));
      when(() => repository.listAccounts()).thenAnswer(
        (_) async => const [
          SeriesAccount(
            id: 'a1',
            name: 'Compte courant',
            institution: 'BNP',
            currency: 'EUR',
          ),
          SeriesAccount(
            id: 'a2',
            name: 'Compte joint',
            institution: 'Revolut',
            currency: 'EUR',
          ),
        ],
      );
      when(() => repository.list()).thenAnswer(
        (_) async => [
          testSeries(id: 's1', label: 'Streamco', accountId: 'a1'),
          testSeries(
            id: 's2',
            label: 'Salle de sport',
            status: SeriesStatus.dismissed,
          ),
          testSeries(
            id: 's3',
            label: 'Musique en ligne',
            accountId: 'a2',
            cadence: Cadence.yearly,
            expectedAmountMinor: -9999,
            status: SeriesStatus.cancelled,
          ),
        ],
      );
    });

    Future<void> openPicker(WidgetTester tester) async {
      final link = find.byKey(const Key('markRecurringPickSeries'));
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
    }

    PrimaryButton confirmButton(WidgetTester tester) =>
        tester.widget(find.byKey(const Key('seriesPickerConfirm')));

    testWidgets('selecting a series only marks it; « Confirmer » adds it', (
      tester,
    ) async {
      final controller = FakeSubscriptionsController();

      await _open(tester, repository: repository, controller: controller);
      await openPicker(tester);

      expect(confirmButton(tester).onPressed, isNull);

      await tester.tap(find.byKey(const Key('seriesPickerRow-s3')));
      await tester.pumpAndSettle();

      expect(controller.attachCalls, isEmpty);
      expect(find.byType(MarkRecurringDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('seriesPickerRow-s3')),
          matching: find.byKey(const Key('seriesPickerSelected')),
        ),
        findsOneWidget,
      );
      expect(confirmButton(tester).onPressed, isNotNull);

      // Another tap moves the selection rather than adding anything.
      await tester.tap(find.byKey(const Key('seriesPickerRow-s1')));
      await tester.pumpAndSettle();

      expect(controller.attachCalls, isEmpty);
      expect(find.byKey(const Key('seriesPickerSelected')), findsOneWidget);

      await tester.tap(find.byKey(const Key('seriesPickerConfirm')));
      await tester.pumpAndSettle();

      final (seriesId, ids) = controller.attachCalls.single;
      expect(seriesId, 's1');
      expect(ids, ['t3']);
      expect(controller.createCalls, isEmpty);
      expect(find.byType(MarkRecurringDialog), findsNothing);
    });
  });
}
