import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/price_history_chart.dart';
import 'package:bastide/features/recurring/presentation/series_detail.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:bastide/core/widgets/app_tooltip.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../support/recurring_fixtures.dart';

String _money(int amountMinor) =>
    formatAmount(amountMinor: amountMinor, currency: 'EUR', locale: 'fr');

SeriesOccurrence _occurrence({
  String id = 'o1',
  required DateTime bookedDate,
  required int amountMinor,
}) => SeriesOccurrence(
  id: id,
  transactionId: 't-$id',
  bookedDate: bookedDate,
  amountMinor: amountMinor,
  currency: 'EUR',
);

Widget _wrap(
  SeriesDetail detail, {
  FakeSubscriptionsController? controller,
  ThemeData? theme,
  Locale locale = const Locale('fr'),
}) {
  return ProviderScope(
    overrides: [
      if (controller != null)
        subscriptionsControllerProvider.overrideWith(() => controller),
      seriesDetailProvider.overrideWith((ref, id) => detail),
      subscriptionAccountsProvider.overrideWith(
        (ref) => [
          const SeriesAccount(
            id: 'a1',
            name: 'Compte courant',
            institution: 'BNP',
            currency: 'EUR',
          ),
        ],
      ),
      subscriptionCategoriesProvider.overrideWith((ref) => []),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        appBar: AppBar(
          actions: const [SeriesDetailTopBarActions(seriesId: 's1')],
        ),
        body: const SeriesDetailView(seriesId: 's1'),
      ),
    ),
  );
}

String _axisLabel(WidgetTester tester, String key) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
    )
    .data!;

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('archive', () {
    testWidgets('« Archiver » puts a live series away', (tester) async {
      _useDesktopSurface(tester);
      final controller = FakeSubscriptionsController(
        initialSeries: [testSeries()],
      );
      await tester.pumpWidget(
        _wrap(
          SeriesDetail(series: testSeries(), occurrences: const []),
          controller: controller,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('seriesDetailMore')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('seriesDetailAddCharge')), findsOneWidget);
      final button = find.byKey(const Key('seriesDetailArchive'));
      expect(
        find.descendant(of: button, matching: find.text('Archiver')),
        findsOneWidget,
      );

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(controller.archiveCalls, ['s1']);
      expect(controller.unarchiveCalls, isEmpty);
    });

    testWidgets('an archived series offers « Désarchiver » and no new charge', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final controller = FakeSubscriptionsController(
        initialArchived: [testSeries(isArchived: true)],
      );
      await tester.pumpWidget(
        _wrap(
          SeriesDetail(
            series: testSeries(isArchived: true),
            occurrences: const [],
          ),
          controller: controller,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('seriesDetailMore')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('seriesDetailAddCharge')), findsNothing);
      final button = find.byKey(const Key('seriesDetailArchive'));
      expect(
        find.descendant(of: button, matching: find.text('Désarchiver')),
        findsOneWidget,
      );

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(controller.unarchiveCalls, ['s1']);
    });
  });

  testWidgets('the detail states the increase with what it costs over a year', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(
        SeriesDetail(
          series: testSeries(
            priceChangeMinor: -200,
            priceChangedAt: DateTime(2026, 4, 15),
          ),
          occurrences: [
            _occurrence(bookedDate: DateTime(2026, 4, 15), amountMinor: -1549),
            _occurrence(
              id: 'o2',
              bookedDate: DateTime(2026, 3, 15),
              amountMinor: -1349,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('seriesIncreaseBanner')), findsOneWidget);
    expect(
      find.text(
        'Hausse : ${_money(1349)} → ${_money(1549)} le 15\u00A0avr. 2026, '
        'soit +${_money(2400)} par an.',
      ),
      findsOneWidget,
    );

    // The banner's icon is the warning `trending-up`; the banner stays neutral.
    final banner = tester.widget<InlineBanner>(
      find.byKey(const Key('seriesIncreaseBanner')),
    );
    expect(banner.icon, LucideIcons300.trendingUp);
    expect(banner.tone, BannerTone.warning);

    // The evidence is on the screen that asks the user to trust the
    // deduction: drawn as a curve, one hoverable point per charge.
    expect(find.byKey(const Key('seriesOccurrence-o1')), findsOneWidget);
    expect(find.byKey(const Key('seriesOccurrence-o2')), findsOneWidget);

    // The literal prices are not lost with the column: the curve's extremes
    // are labelled, unsigned, on the value axis.
    expect(_axisLabel(tester, 'seriesPriceAxisMax'), _money(1549));
    expect(_axisLabel(tester, 'seriesPriceAxisMin'), _money(1349));

    // The account the series belongs to, and where it came from.
    expect(
      find.text('BNP — Compte courant · détecté depuis décembre 2025'),
      findsOneWidget,
    );
  });

  testWidgets('hovering a charge names it at once in the shared chart card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(
        SeriesDetail(
          series: testSeries(
            priceChangeMinor: -200,
            priceChangedAt: DateTime(2026, 4, 15),
          ),
          occurrences: [
            _occurrence(bookedDate: DateTime(2026, 4, 15), amountMinor: -1549),
            _occurrence(
              id: 'o2',
              bookedDate: DateTime(2026, 3, 15),
              amountMinor: -1349,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(
      // Near its own point: the two charges' columns overlap mid-plot.
      tester
          .getRect(find.byKey(const Key('seriesOccurrence-o2')))
          .centerLeft
          .translate(AppChart.valueGutter + 4, 0),
    );
    await tester.pump();

    // One frame, no Tooltip delay, as on every other chart.
    final card = find.byKey(const Key('seriesPriceTooltip'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PriceHistoryChart),
        matching: find.byType(AppTooltip),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining(_money(-1349), findRichText: true),
      ),
      findsOneWidget,
    );

    await gesture.moveTo(Offset.zero);
    await tester.pump();
    expect(card, findsNothing);
  });

  testWidgets('« Modifier » opens the edit modal', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        SeriesDetail(series: testSeries(), occurrences: const []),
        controller: FakeSubscriptionsController(initialSeries: [testSeries()]),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('seriesDetailEdit')));
    await tester.pumpAndSettle();

    expect(find.text('Modifier le paiement récurrent'), findsOneWidget);
  });

  testWidgets('a failed load says nothing was changed and offers a retry', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          seriesDetailProvider.overrideWith(
            (ref, id) => Future<SeriesDetail>.error(StateError('boom')),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SeriesDetailView(seriesId: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Ce paiement récurrent n’a pas pu être chargé. Rien n’a été modifié.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('seriesDetailRetryButton')), findsOneWidget);
  });

  // The window widths the app is drawn and launched at: the 1440 frame, the
  // runner's 1280 default, and a narrow 1000.
}
