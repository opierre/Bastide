import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/core/widgets/status_text.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/domain/recurring_summary.dart';
import 'package:bastide/features/recurring/presentation/subscriptions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';
import '../../support/pump_panel.dart';
import 'package:bastide/core/widgets/app_icon.dart';

/// The panel's own money formatting, so the expectations can't drift from the
/// locale's separators (French uses a narrow no-break space before « € »).
String _money(int amountMinor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(amountMinor, currency: 'EUR');

Widget _wrap({
  required RecurringApi controller,
  Locale locale = const Locale('fr'),
  bool withTopBar = false,
  ThemeMode? theme,
}) {
  return panelApp(
    Scaffold(
      appBar: withTopBar
          ? AppBar(actions: const [SubscriptionsTopBarActions()])
          : null,
      body: const SubscriptionsScreen(),
    ),
    api: controller.api,
    locale: locale,
    theme: theme,
  );
}

/// The panel is drawn for the 1440×900 desktop frame the design targets — the
/// table runs to a 230 px Statut column and needs the width it was drawn at.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'a healthy row renders cadence, a neutral amount and the next date',
    (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(
          controller: RecurringApi(
            FakeApi(),
            series: [testSeries()],
            summary: testSummary(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mensuel'), findsOneWidget);
      expect(find.text('15\u00A0mai'), findsOneWidget);

      // Unsigned and in the primary ink: an expected charge is not a ledger
      // entry, so the money rule's red would state something false about it.
      final amount = tester.widget<AmountText>(
        find.byKey(const Key('seriesAmount-s1')),
      );
      expect(amount.amountMinor, 1549);
      expect(amount.colorize, isFalse);
      expect(find.text(_money(1549)), findsOneWidget);

      // Nothing is wrong with this subscription, so the État cell is empty.
      expect(find.byType(StatusText), findsNothing);
    },
  );

  testWidgets('a lifecycle action patches the series and refreshes the row', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = RecurringApi(
      FakeApi(),
      series: [testSeries()],
      summary: testSummary(),
    );
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('seriesMenu-s1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('seriesActionConfirm-s1')));
    await tester.pumpAndSettle();

    expect(controller.patched.single.$1, 's1');
    expect(controller.patched.single.$2, {'status': 'confirmed'});
  });

  testWidgets(
    'a lifecycle action answered by a plain-text 500 shows the action error',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = RecurringApi(
        FakeApi(),
        series: [testSeries()],
        summary: testSummary(),
      );
      // An unhandled backend exception: Starlette's body, not the envelope.
      controller.api.failRaw(
        'PATCH',
        '/recurring/:id',
        500,
        'Internal Server Error',
      );
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('seriesMenu-s1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('seriesActionConfirm-s1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('subscriptionsActionError')), findsOneWidget);
    },
  );

  group('archive', () {
    testWidgets('an archived series leaves the list and can be restored', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final controller = RecurringApi(
        FakeApi(),
        series: [
          testSeries(),
          testSeries(id: 's2', label: 'Gymfit Club'),
        ],
        summary: testSummary(activeCount: 2),
      );
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      // Nothing archived yet, so no link to reveal an empty list.
      expect(
        find.byKey(const Key('subscriptionsArchivedToggle')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('seriesMenu-s2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('seriesActionArchive-s2')));
      await tester.pumpAndSettle();

      expect(controller.archivedIds, ['s2']);
      expect(find.byKey(const Key('seriesRow-s2')), findsNothing);
      expect(find.text('Afficher les paiements archivés (1)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('subscriptionsArchivedToggle')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('subscriptionsArchivedSection')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('seriesRow-s2')), findsOneWidget);
      expect(find.text('Masquer les paiements archivés (1)'), findsOneWidget);

      // An archived row offers only « Désarchiver ».
      await tester.tap(find.byKey(const Key('seriesMenu-s2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('seriesActionArchive-s2')), findsNothing);
      expect(find.byKey(const Key('seriesActionEdit-s2')), findsNothing);
      expect(find.text('Désarchiver'), findsOneWidget);
      await tester.tap(find.byKey(const Key('seriesActionUnarchive-s2')));
      await tester.pumpAndSettle();

      expect(controller.unarchivedIds, ['s2']);
      expect(find.byKey(const Key('seriesRow-s2')), findsOneWidget);
      expect(
        find.byKey(const Key('subscriptionsArchivedSection')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('subscriptionsArchivedToggle')),
        findsNothing,
      );
    });
  });

  testWidgets(
    'the empty state button runs the top bar detection, toast included',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = RecurringApi(FakeApi());
      final detection = controller.api.hold('POST', '/recurring/detect');
      await tester.pumpWidget(_wrap(controller: controller, withTopBar: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('subscriptionsEmptyDetectButton')));
      await tester.pump();

      expect(controller.api.callsTo('POST', '/recurring/detect'), hasLength(1));
      // One running state for both buttons: the top bar's spins too.
      expect(find.byKey(const Key('appButtonSpinner')), findsNWidgets(2));
      final topBar = tester.widget<AppButton>(
        find.byKey(const Key('subscriptionsDetectButton')),
      );
      expect(topBar.isLoading, isTrue);

      detection.complete({'created_count': 2, 'updated_count': 1});
      await tester.pump();
      await tester.pump();

      expect(
        find.text('2 nouveaux paiements récurrents détectés'),
        findsOneWidget,
      );
      expect(find.text('1 série existante mise à jour'), findsOneWidget);
      expect(find.byKey(const Key('appButtonSpinner')), findsNothing);

      // Let the toast withdraw so no timer outlives the test.
      await tester.pump(const Duration(seconds: 7));
    },
  );

  testWidgets('the panel renders in English with the strings frame ⑤ pins', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        locale: const Locale('en'),
        controller: RecurringApi(
          FakeApi(),
          series: [
            testSeries(),
            testSeries(
              id: 's2',
              label: 'Basic-Fit',
              expectedAmountMinor: -2999,
            ),
            testSeries(
              id: 's3',
              label: 'Canal+',
              status: SeriesStatus.cancelled,
            ),
          ],
          summary: testSummary(
            activeCount: 2,
            missed: [
              MissedCharge(
                seriesId: 's2',
                expectedOn: DateTime(2026, 5, 5),
                daysLate: 9,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly'), findsNWidgets(3));
    expect(find.text('Missed charge for 9\u00A0days'), findsOneWidget);
    expect(find.textContaining('Cancelled, last charge on'), findsOneWidget);
    // Netflix and the cancelled Canal+ share a price in this fixture.
    expect(find.text(_money(1549, locale: 'en')), findsNWidgets(2));
    expect(find.text('Monthly cost'), findsOneWidget);
    expect(find.text('Worth a look'), findsOneWidget);
    expect(find.text('1 missed charge'), findsOneWidget);
  });

  for (final (locale, next, cancelled) in const [
    ('fr', '15 mai', 'Résilié, dernier prélèvement le 15 avril 2026'),
    ('en', 'May 15', 'Cancelled, last charge on April 15, 2026'),
  ]) {
    testWidgets('a row dates its next charge without the year and a '
        'cancelled one its last charge in full ($locale)', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(
          locale: Locale(locale),
          controller: RecurringApi(
            FakeApi(),
            series: [
              testSeries(),
              testSeries(id: 's3', status: SeriesStatus.cancelled),
            ],
            summary: testSummary(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(next), findsOneWidget);
      expect(find.text(cancelled), findsOneWidget);
    });
  }

  testWidgets('a row opens its series under the « Abonnements » crumb', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final series = testSeries();
    await tester.pumpWidget(
      panelApp(
        Scaffold(
          appBar: AppBar(
            title: const SubscriptionsTitle(),
            actions: const [SubscriptionsTopBarActions()],
          ),
          body: const SubscriptionsScreen(),
        ),
        api: RecurringApi(
          FakeApi(),
          series: [series],
          summary: testSummary(),
        ).api,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('titleBarCrumb')), findsNothing);
    expect(find.byKey(const Key('subscriptionsDetectButton')), findsOneWidget);

    await tester.tap(find.byKey(const Key('seriesRow-s1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('seriesDetail')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('titleBarCrumb'))).data,
      'Abonnements',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('titleBarTitle'))).data,
      'Netflix',
    );
    // The detail's own controls replace « Détecter ».
    expect(find.byKey(const Key('subscriptionsDetectButton')), findsNothing);
    expect(find.byKey(const Key('seriesDetailEdit')), findsOneWidget);
    expect(find.byKey(const Key('seriesDetailAddCharge')), findsOneWidget);
    expect(find.byKey(const Key('seriesDetailArchive')), findsOneWidget);

    await tester.tap(find.byKey(const Key('titleBarCrumb')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('seriesDetail')), findsNothing);
    expect(find.byKey(const Key('seriesRow-s1')), findsOneWidget);
  });

  group('merge suggestion', () {
    MergeSuggestion suggestion() => MergeSuggestion(
      target: testSeries(id: 's2', label: 'STREAMCO - STREAMCO TV'),
      source: testSeries(label: 'STREAMCO'),
    );

    testWidgets('names both labels and merges on « Fusionner »', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final pair = suggestion();
      final controller = RecurringApi(
        FakeApi(),
        series: [pair.source, pair.target],
        summary: testSummary(),
        mergeSuggestions: [pair],
      );
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('subscriptionsMergeText')))
            .data,
        '« STREAMCO » et « STREAMCO - STREAMCO TV » semblent être le même '
        'abonnement, renommé par la banque.',
      );
      // Informational, never a warning: the neutral banner with `merge`.
      final banner = tester.widget<InlineBanner>(
        find.byKey(const Key('subscriptionsMergeBanner')),
      );
      expect(banner.icon, AppIcons.merge);
      expect(banner.tone, BannerTone.info);

      await tester.tap(find.byKey(const Key('subscriptionsMergeAction')));
      await tester.pumpAndSettle();

      expect(controller.merged.single.$1, pair.target.id);
      expect(controller.merged.single.$2, {'source_id': pair.source.id});
      expect(find.byKey(const Key('subscriptionsMergeBanner')), findsNothing);
      expect(find.text('Abonnements fusionnés'), findsOneWidget);
      // Let the toast withdraw before the test tears down.
      await tester.pump(const Duration(seconds: 7));
    });

    testWidgets('« Ce sont deux abonnements » keeps the pair apart', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final pair = suggestion();
      final controller = RecurringApi(
        FakeApi(),
        series: [pair.source, pair.target],
        summary: testSummary(),
        mergeSuggestions: [pair],
      );
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('subscriptionsMergeKeepApart')));
      await tester.pumpAndSettle();

      expect(controller.keptApart, [
        {'target_id': pair.target.id, 'source_id': pair.source.id},
      ]);
      expect(controller.merged, isEmpty);
      expect(find.byKey(const Key('subscriptionsMergeBanner')), findsNothing);
    });
  });
}
