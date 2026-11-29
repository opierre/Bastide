import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/series_detail.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/recurring_fixtures.dart';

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
