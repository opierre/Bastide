import 'dart:async';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/runs/run_event.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/features/rules/application/rule_packs_controller.dart';
import 'package:bastide/features/rules/domain/rule_pack.dart';
import 'package:bastide/features/rules/presentation/rule_pack_import_sheet.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/rules_api.dart';
import '../../support/transactions_api.dart' show categoryJson;
import '../../support/pack_import_runs.dart';

class MockApiClient extends Mock implements ApiClient {}

final _preview = RulePackPreview.fromJson(const {
  'name': 'Commerces du quartier',
  'total': 3,
  'new_count': 3,
  'duplicate_count': 0,
  'unresolved': <String>[],
  'would_match_count': 12,
  'samples': <Map<String, dynamic>>[],
  'logo_count': 3,
  'logo_download_count': 3,
});

final _pending = PendingRulePack(preview: _preview, builtinId: 'fr-common');

Map<String, dynamic> _result({
  int recategorized = 0,
  List<Map<String, dynamic>> failures = const [],
}) => {
  'created_count': 3,
  'skipped_count': 0,
  'unresolved': <String>[],
  'recategorized_count': recategorized,
  'logo_count': 3 - failures.length,
  'logo_skipped_count': 0,
  'logo_failures': failures,
};

void main() {
  late MockApiClient apiClient;
  late MockRunProgressClient progress;
  late StreamController<RunUpdate> updates;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    apiClient = MockApiClient();
    progress = MockRunProgressClient();
    updates = StreamController<RunUpdate>.broadcast();
    when(() => progress.watch(any())).thenAnswer((_) => updates.stream);
    when(
      () =>
          apiClient.post('/rules/packs/import-runs', body: any(named: 'body')),
    ).thenAnswer((_) async => packImportRunJson());
    addTearDown(updates.close);
  });

  void snapshotIs(Map<String, dynamic> json) => when(
    () => apiClient.get('/rules/packs/import-runs/$packImportRunId'),
  ).thenAnswer((_) async => json);

  List<Override> overrides() {
    when(
      () => apiClient.get('/rules'),
    ).thenAnswer((_) async => [for (final rule in <Rule>[]) ruleJson(rule)]);
    when(() => apiClient.get('/categories')).thenAnswer(
      (_) async => [
        for (final category in <AppCategory>[]) categoryJson(category),
      ],
    );
    return [
      apiClientProvider.overrideWithValue(apiClient),
      runProgressClientProvider.overrideWithValue(progress),
    ];
  }

  for (final locale in const [Locale('fr'), Locale('en')]) {
    final l10n = lookupAppLocalizations(locale);

    group('${locale.languageCode}: the import sheet', () {
      Future<void> openSheet(WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides(),
            child: MaterialApp(
              locale: locale,
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => RulePackImportSheet(pending: _pending),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      Future<void> importWithLogos(WidgetTester tester) async {
        await openSheet(tester);
        final checkbox = find.byKey(const Key('rulePackDownloadLogos'));
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pump();
        await tester.tap(find.byKey(const Key('rulePackImportConfirm')));
        await tester.pump();
        await tester.pump();
      }

      Future<void> push(WidgetTester tester, RunUpdate update) async {
        updates.add(update);
        await tester.pump();
        await tester.pump();
      }

      testWidgets('shows the logo progress advancing to the total, then '
          'closes on the toast and lists the logos not added', (tester) async {
        snapshotIs(
          packImportRunJson(
            status: 'finished',
            logoDone: 3,
            logoTotal: 3,
            result: _result(
              failures: [
                {
                  'index': 1,
                  'pattern': 'LIBRAIRIE DES QUAIS',
                  'reason': 'download_failed',
                },
              ],
            ),
          ),
        );
        await importWithLogos(tester);

        await push(
          tester,
          RunEventUpdate(packImportEvent(RunEventType.started, total: 3)),
        );
        expect(find.byKey(const Key('rulePackLogoProgress')), findsOneWidget);
        expect(find.text(l10n.rulePackLogoProgress(0, 3)), findsOneWidget);
        expect(find.text(l10n.rulePackLogoProgressNotice), findsOneWidget);
        // The form gives way to the bar, and the sheet can't be closed while
        // the run it would lose the result of is going.
        expect(find.byKey(const Key('rulePackImportConfirm')), findsNothing);
        final cancel = tester.widget<AppButton>(
          find.byKey(const Key('rulePackImportCancel')),
        );
        expect(cancel.onPressed, isNull);

        for (final done in [1, 2, 3]) {
          await push(
            tester,
            RunEventUpdate(
              packImportEvent(RunEventType.progress, done: done, total: 3),
            ),
          );
          expect(find.text(l10n.rulePackLogoProgress(done, 3)), findsOneWidget);
        }

        await push(
          tester,
          RunEventUpdate(
            packImportEvent(RunEventType.finished, done: 3, total: 3),
          ),
        );
        await tester.pumpAndSettle();

        // An import that downloaded logos ends like any other: the sheet
        // closes on the toast, and the logos that failed follow in their
        // acknowledgement.
        expect(find.byType(RulePackImportSheet), findsNothing);
        expect(find.text(l10n.rulePackImportedTitle(3)), findsOneWidget);
        expect(find.byType(RulePackLogoFailuresModal), findsOneWidget);
        expect(find.text(l10n.rulePackLogoFailuresTitle(1)), findsOneWidget);
        expect(
          find.text(
            l10n.rulePackLogoFailureDownloadFailed('LIBRAIRIE DES QUAIS'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('rulePackLogoFailuresClose')));
        await tester.pumpAndSettle();
        expect(find.byType(RulePackLogoFailuresModal), findsNothing);
      });

      testWidgets('an import whose progress stream ends is read again, and '
          'a second import still shows live progress', (tester) async {
        // The first stream ends with the run still going, as when the backend
        // restarts; the second import listens on a fresh one.
        final first = StreamController<RunUpdate>();
        final streams = [first.stream, updates.stream];
        when(
          () => progress.watch(any()),
        ).thenAnswer((_) => streams.removeAt(0));
        snapshotIs(
          packImportRunJson(
            status: 'failed',
            logoDone: 1,
            logoTotal: 3,
            errorMessage: 'The rule pack import could not finish.',
          ),
        );
        await importWithLogos(tester);
        first.add(
          RunEventUpdate(packImportEvent(RunEventType.started, total: 3)),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text(l10n.rulePackLogoProgress(0, 3)), findsOneWidget);

        await first.close();
        await tester.pumpAndSettle();
        expect(find.text(l10n.rulePackImportRunFailed), findsOneWidget);

        const secondRunId = 'pack-run-2';
        when(
          () => apiClient.post(
            '/rules/packs/import-runs',
            body: any(named: 'body'),
          ),
        ).thenAnswer((_) async => packImportRunJson(id: secondRunId));
        await tester.tap(find.byKey(const Key('rulePackImportConfirm')));
        await tester.pump();
        await tester.pump();
        await push(
          tester,
          RunEventUpdate(
            packImportEvent(
              RunEventType.progress,
              runId: secondRunId,
              done: 2,
              total: 3,
            ),
          ),
        );
        expect(find.text(l10n.rulePackLogoProgress(2, 3)), findsOneWidget);
        verify(() => progress.watch(secondRunId)).called(1);
      });

      testWidgets('a failed run says so in the sheet and allows a retry', (
        tester,
      ) async {
        snapshotIs(
          packImportRunJson(
            status: 'failed',
            logoDone: 1,
            logoTotal: 3,
            errorMessage: 'The rule pack import could not finish.',
          ),
        );
        await importWithLogos(tester);
        await push(
          tester,
          RunEventUpdate(packImportEvent(RunEventType.started, total: 3)),
        );

        await push(
          tester,
          RunEventUpdate(
            packImportEvent(RunEventType.failed, done: 1, total: 3),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.rulePackImportRunFailed), findsOneWidget);
        expect(find.byKey(const Key('rulePackImportConfirm')), findsOneWidget);
        // The backend's English message is never shown as is.
        expect(
          find.text('The rule pack import could not finish.'),
          findsNothing,
        );
      });
    });
  }
}
