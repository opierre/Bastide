import 'dart:async';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/core/widgets/status_text.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/domain/recurring_summary.dart';
import 'package:bastide/features/recurring/presentation/subscriptions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../support/recurring_fixtures.dart';

/// The panel's own money formatting, so the expectations can't drift from the
/// locale's separators (French uses a narrow no-break space before « € »).
String _money(int amountMinor, {String locale = 'fr'}) =>
    formatAmount(amountMinor: amountMinor, currency: 'EUR', locale: locale);

Widget _wrap({
  required FakeSubscriptionsController controller,
  Locale locale = const Locale('fr'),
  List<AppCategory> categories = const [],
  List<SeriesAccount> accounts = const [],
  bool withTopBar = false,
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      subscriptionsControllerProvider.overrideWith(() => controller),
      subscriptionCategoriesProvider.overrideWith((ref) => categories),
      subscriptionAccountsProvider.overrideWith((ref) => accounts),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        appBar: withTopBar
            ? AppBar(actions: const [SubscriptionsTopBarActions()])
            : null,
        body: const SubscriptionsScreen(),
      ),
    ),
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
          controller: FakeSubscriptionsController(
            initialSeries: [testSeries()],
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
    final controller = FakeSubscriptionsController(
      initialSeries: [testSeries()],
      summary: testSummary(),
    );
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('seriesMenu-s1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('seriesActionConfirm-s1')));
    await tester.pumpAndSettle();

    expect(controller.statusCalls, [('s1', SeriesStatus.confirmed)]);
  });

  group('archive', () {
    testWidgets('an archived series leaves the list and can be restored', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final controller = FakeSubscriptionsController(
        initialSeries: [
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

      expect(controller.archiveCalls, ['s2']);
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

      expect(controller.unarchiveCalls, ['s2']);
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

  testWidgets('a refused transition shows a message and keeps the list', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller =
        FakeSubscriptionsController(
            initialSeries: [testSeries()],
            summary: testSummary(),
          )
          ..errorOnStatusChange = const ApiFailure(
            code: 'RECURRING_INVALID_TRANSITION',
            message: 'nope',
          );
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('seriesMenu-s1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('seriesActionConfirm-s1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('subscriptionsActionError')), findsOneWidget);
    expect(
      find.text("Ce changement de statut n’est pas possible pour ce paiement."),
      findsOneWidget,
    );
    expect(find.byKey(const Key('seriesRow-s1')), findsOneWidget);
  });

  testWidgets(
    'the empty state button runs the top bar detection, toast included',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = FakeSubscriptionsController()
        ..detectGate = Completer<void>();
      await tester.pumpWidget(_wrap(controller: controller, withTopBar: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('subscriptionsEmptyDetectButton')));
      await tester.pump();

      expect(controller.detectCalls, 1);
      // One running state for both buttons: the top bar's spins too.
      expect(find.byKey(const Key('appButtonSpinner')), findsNWidgets(2));
      final topBar = tester.widget<AppButton>(
        find.byKey(const Key('subscriptionsDetectButton')),
      );
      expect(topBar.isLoading, isTrue);

      controller.detectGate!.complete();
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
        controller: FakeSubscriptionsController(
          initialSeries: [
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
            cancelledCount: 1,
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

  testWidgets('a row opens its series under the « Abonnements » crumb', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final series = testSeries();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          subscriptionsControllerProvider.overrideWith(
            () => FakeSubscriptionsController(
              initialSeries: [series],
              summary: testSummary(),
            ),
          ),
          subscriptionCategoriesProvider.overrideWith((ref) => []),
          subscriptionAccountsProvider.overrideWith((ref) => []),
          seriesDetailProvider.overrideWith(
            (ref, id) => SeriesDetail(series: series, occurrences: const []),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            appBar: AppBar(
              title: const SubscriptionsTitle(),
              actions: const [SubscriptionsTopBarActions()],
            ),
            body: const SubscriptionsScreen(),
          ),
        ),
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
    expect(find.byKey(const Key('seriesDetailMore')), findsOneWidget);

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
      final controller = FakeSubscriptionsController(
        initialSeries: [pair.source, pair.target],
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
      expect(banner.icon, LucideIcons300.merge);
      expect(banner.tone, BannerTone.info);

      await tester.tap(find.byKey(const Key('subscriptionsMergeAction')));
      await tester.pumpAndSettle();

      expect(controller.mergeCalls, [pair]);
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
      final controller = FakeSubscriptionsController(
        initialSeries: [pair.source, pair.target],
        summary: testSummary(),
        mergeSuggestions: [pair],
      );
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('subscriptionsMergeKeepApart')));
      await tester.pumpAndSettle();

      expect(controller.keepApartCalls, [pair]);
      expect(controller.mergeCalls, isEmpty);
      expect(find.byKey(const Key('subscriptionsMergeBanner')), findsNothing);
    });
  });

  group('sorting', () {
    FakeSubscriptionsController controller() => FakeSubscriptionsController(
      initialSeries: [
        testSeries(
          id: 's1',
          label: 'Gym',
          expectedAmountMinor: -2999,
          nextExpectedDate: DateTime(2026, 5, 20),
        ),
        testSeries(
          id: 's2',
          label: 'Assurance',
          expectedAmountMinor: -4500,
          status: SeriesStatus.cancelled,
        ),
        testSeries(
          id: 's3',
          label: 'Musique',
          expectedAmountMinor: -1099,
          nextExpectedDate: DateTime(2026, 5, 16),
        ),
      ],
      summary: testSummary(activeCount: 2),
    );

    Finder header(String label) => find.descendant(
      of: find.byKey(const Key('seriesTableHeader')),
      matching: find.text(label),
    );

    IconData? sortIcon(WidgetTester tester) =>
        tester.widget<Icon>(find.byKey(const Key('appTableSortIcon'))).icon;

    /// The row ids top to bottom, as drawn.
    List<String> drawnOrder(WidgetTester tester) {
      double top(String id) =>
          tester.getTopLeft(find.byKey(Key('seriesRow-$id'))).dy;
      return ['s1', 's2', 's3']..sort((a, b) => top(a).compareTo(top(b)));
    }

    testWidgets('clicking a header sorts on it, clicking again reverses', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(controller: controller()));
      await tester.pumpAndSettle();

      // Opens on the soonest charge, the cancelled series last.
      expect(drawnOrder(tester), ['s3', 's1', 's2']);
      expect(sortIcon(tester), LucideIcons300.chevronUp);

      await tester.tap(header('Montant'));
      await tester.pumpAndSettle();
      expect(drawnOrder(tester), ['s1', 's3', 's2']);
      expect(sortIcon(tester), LucideIcons300.chevronDown);

      await tester.tap(header('Montant'));
      await tester.pumpAndSettle();
      expect(drawnOrder(tester), ['s3', 's1', 's2']);
      expect(sortIcon(tester), LucideIcons300.chevronUp);

      await tester.tap(header('Abonnement'));
      await tester.pumpAndSettle();
      expect(drawnOrder(tester), ['s1', 's3', 's2']);
    });
  });
}
