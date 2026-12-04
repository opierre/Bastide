import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/series_detail.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';

/// Pumps the detail of `s1`. With [detail], the server answers exactly it;
/// without, the detail follows [controller]'s series through every write.
Widget _wrap(
  SeriesDetail? detail, {
  RecurringApi? controller,
  ThemeData? theme,
  Locale locale = const Locale('fr'),
}) {
  final backend =
      controller ?? RecurringApi(FakeApi(), series: [detail!.series]);
  if (detail != null) {
    backend.api.on(
      'GET',
      '/recurring/${detail.series.id}',
      (_) => seriesDetailJson(detail),
    );
  }
  backend.api.reply('GET', '/accounts', [
    {
      'id': 'a1',
      'name': 'Compte courant',
      'institution': 'BNP',
      'currency': 'EUR',
    },
  ]);
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(backend.api)],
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

String _money(int minor) =>
    AppFormats.forLocale('fr').money(minor, currency: 'EUR');

/// The text of the hover card under [key].
String _card(WidgetTester tester, String key) => tester
    .widget<RichText>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(RichText),
      ),
    )
    .text
    .toPlainText();

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The detail as the user reaches it, from the loaded list of subscriptions.
Future<void> _openFromList(WidgetTester tester) async {
  await ProviderScope.containerOf(
    tester.element(find.byType(SeriesDetailView)),
  ).read(subscriptionsControllerProvider.future);
  await tester.pumpAndSettle();
}

void main() {
  group('archive', () {
    testWidgets('« Archiver » puts a live series away', (tester) async {
      _useDesktopSurface(tester);
      final controller = RecurringApi(FakeApi(), series: [testSeries()]);
      await tester.pumpWidget(
        _wrap(
          SeriesDetail(series: testSeries(), occurrences: const []),
          controller: controller,
        ),
      );
      await tester.pumpAndSettle();
      await _openFromList(tester);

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

      expect(controller.archivedIds, ['s1']);
      expect(controller.unarchivedIds, isEmpty);
    });

    testWidgets('an archived series offers « Désarchiver » and no new charge', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final controller = RecurringApi(
        FakeApi(),
        archived: [testSeries(isArchived: true)],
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
      await _openFromList(tester);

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

      expect(controller.unarchivedIds, ['s1']);
    });

    testWidgets(
      'a detail opened before the list loads archives and unarchives',
      (tester) async {
        _useDesktopSurface(tester);
        final controller = RecurringApi(FakeApi(), series: [testSeries()]);
        // Opened from the dashboard's « À venir »: the list was never read.
        await tester.pumpWidget(_wrap(null, controller: controller));
        await tester.pumpAndSettle();
        expect(controller.api.callsTo('GET', '/recurring'), isEmpty);

        final button = find.byKey(const Key('seriesDetailArchive'));
        Future<void> choose(String label) async {
          await tester.tap(find.byKey(const Key('seriesDetailMore')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(of: button, matching: find.text(label)),
          );
          await tester.pumpAndSettle();
        }

        await choose('Archiver');
        expect(controller.archivedIds, ['s1']);
        expect(
          find.text('L’archivage de ce paiement n’a pas pu être modifié.'),
          findsNothing,
        );

        await choose('Désarchiver');
        expect(controller.unarchivedIds, ['s1']);
        expect(
          find.text('L’archivage de ce paiement n’a pas pu être modifié.'),
          findsNothing,
        );

        // The list, once shown, is read after both writes.
        final state = await ProviderScope.containerOf(
          tester.element(find.byType(SeriesDetailView)),
        ).read(subscriptionsControllerProvider.future);
        expect(state.series.map((s) => s.id), ['s1']);
        expect(state.archived, isEmpty);
        final calls = controller.api.calls;
        expect(
          calls.lastIndexWhere((c) => c.path == '/recurring'),
          greaterThan(
            calls.lastIndexWhere((c) => c.path == '/recurring/s1/unarchive'),
          ),
        );
      },
    );
  });

  testWidgets('« Modifier » opens the edit modal', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        SeriesDetail(series: testSeries(), occurrences: const []),
        controller: RecurringApi(FakeApi(), series: [testSeries()]),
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
          apiClientProvider.overrideWithValue(
            FakeApi()..fail('GET', '/recurring/:id'),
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

  testWidgets(
    'hovering a charge names its date and amount, and the step its change',
    (tester) async {
      _useDesktopSurface(tester);
      final series = testSeries(
        priceChangeMinor: -200,
        priceChangedAt: DateTime(2026, 4, 15),
      );
      SeriesOccurrence charge(String id, DateTime date, int amount) =>
          SeriesOccurrence(
            id: id,
            transactionId: 't$id',
            bookedDate: date,
            amountMinor: amount,
            currency: 'EUR',
          );
      await tester.pumpWidget(
        _wrap(
          SeriesDetail(
            series: series,
            // Newest first, as the detail holds them.
            occurrences: [
              charge('o3', DateTime(2026, 4, 15), -1549),
              charge('o2', DateTime(2026, 3, 15), -1349),
              charge('o1', DateTime(2026, 2, 15), -1349),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      Future<String> hover(int index) async {
        final slot = tester.getRect(find.byKey(Key('seriesPriceSlot-$index')));
        await mouse.moveTo(slot.center);
        await tester.pump();
        return _card(tester, 'seriesPriceTooltip');
      }

      final first = await hover(0);
      expect(first, contains('15/02/2026'));
      expect(first, contains(_money(-1349)));
      expect(first, isNot(contains('→')));

      final stepped = await hover(2);
      expect(stepped, contains(_money(-1549)));
      expect(stepped, contains('${_money(1349)} → ${_money(1549)}'));

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(find.byKey(const Key('seriesPriceTooltip')), findsNothing);
    },
  );

  // The window widths the app is drawn and launched at: the 1440 frame, the
  // runner's 1280 default, and a narrow 1000.
}
