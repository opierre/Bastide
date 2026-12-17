import 'package:bastide/app/text_scale_provider.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/router/routes.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/core/widgets/shell/app_shell.dart';
import 'package:bastide/features/recurring/application/subscriptions_controller.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/series_detail.dart';
import 'package:bastide/features/recurring/presentation/subscriptions_screen.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/categories_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/fake_ui_preferences.dart';
import '../../support/keyboard.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';
import '../../support/pump_panel.dart';
import '../../support/route_probe.dart';
import '../../support/transactions_api.dart';

/// Pumps the detail of `s1`. With [detail], the server answers exactly it;
/// without, the detail follows [controller]'s series through every write.
Widget _wrap(
  SeriesDetail? detail, {
  RecurringApi? controller,
  ThemeMode? theme,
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
  return panelApp(
    Scaffold(
      appBar: AppBar(
        actions: const [SeriesDetailTopBarActions(seriesId: 's1')],
      ),
      body: const SeriesDetailView(seriesId: 's1'),
    ),
    api: backend.api,
    locale: locale,
    theme: theme,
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

      expect(find.byKey(const Key('seriesDetailAddCharge')), findsNothing);
      final edit = find.byKey(const Key('seriesDetailEdit'));
      expect(tester.widget<AppButton>(edit).onPressed, isNull);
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

  testWidgets('an ignored series takes no new charge', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        SeriesDetail(
          series: testSeries(status: SeriesStatus.dismissed),
          occurrences: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Modifier'), findsOneWidget);
    expect(find.text('Ajouter une opération'), findsNothing);
    expect(find.text('Archiver'), findsOneWidget);
  });

  for (final (locale, labels) in [
    (const Locale('fr'), ['Modifier', 'Ajouter une opération', 'Archiver']),
    (const Locale('en'), ['Edit', 'Add a transaction', 'Archive']),
  ]) {
    for (final scale in [AppTextScale.large, AppTextScale.xlarge]) {
      testWidgets('every action fits the title bar of the smallest window, '
          '${locale.languageCode} at $scale', (tester) async {
        tester.view.physicalSize = AppSizes.windowMin;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final series = testSeries(
          label: 'Abonnement annuel au nom particulièrement long ' * 4,
        );
        final backend = RecurringApi(FakeApi(), series: [series]);
        await tester.pumpWidget(
          panelApp(
            AppShell(
              currentPath: AppRoutes.subscriptions,
              onNavigate: (_) {},
              titleBuilder: (_) => const SubscriptionsTitle(),
              actionsBuilder: (_) => const [SubscriptionsTopBarActions()],
              child: const SizedBox.expand(),
            ),
            api: backend.api,
            locale: locale,
            overrides: [
              uiPreferencesStoreProvider.overrideWithValue(
                FakeUiPreferencesStore(),
              ),
              textScaleProvider.overrideWithValue(scale),
            ],
          ),
        );
        ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        ).read(selectedSeriesProvider.notifier).open(series.id);
        await tester.pumpAndSettle();

        // An overflow would have failed the pump; the actions also read in
        // order, after the title and before the window controls.
        final edges = [
          tester.getTopRight(find.byKey(const Key('titleBarTitle'))).dx,
          for (final label in labels) ...[
            tester.getTopLeft(find.widgetWithText(AppButton, label)).dx,
            tester.getTopRight(find.widgetWithText(AppButton, label)).dx,
          ],
          tester.getTopLeft(find.byKey(const Key('windowControls'))).dx,
        ];
        expect(edges, [...edges]..sort());
      });
    }
  }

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
      panelApp(
        const Scaffold(body: SeriesDetailView(seriesId: 's1')),
        api: FakeApi()..fail('GET', '/recurring/:id'),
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

  testWidgets('the detail lists the series\' charges, newest first, and a '
      'row opens the operation', (tester) async {
    _useDesktopSurface(tester);
    final series = testSeries();
    Transaction charge(String id, DateTime date) => Transaction(
      id: id,
      accountId: 'a1',
      bookedDate: date,
      valueDate: null,
      amountMinor: -1349,
      currency: 'EUR',
      descriptionRaw: 'PRLV STREAMCO',
      descriptionClean: 'Streamco',
      memo: null,
      merchant: null,
      category: null,
      categorizationSource: CategorizationSource.uncategorized,
      categorizationConfidence: null,
      needsReview: true,
      fitid: null,
      dedupHash: 'h-$id',
      createdAt: DateTime.utc(2026, 3, 1),
      updatedAt: DateTime.utc(2026, 3, 1),
    );
    final backend = RecurringApi(FakeApi(), series: [series]);
    backend.api
      ..on(
        'GET',
        '/recurring/${series.id}',
        (_) => seriesDetailJson(
          SeriesDetail(
            series: series,
            occurrences: [
              for (final (id, month) in [('t2', 2), ('t1', 1)])
                SeriesOccurrence(
                  id: 'o$id',
                  transactionId: id,
                  bookedDate: DateTime(2026, month, 15),
                  amountMinor: -1349,
                  currency: 'EUR',
                ),
            ],
          ),
        ),
      )
      ..reply('GET', '/accounts', const <Object>[]);
    // The server sorts them; the detail keeps its order.
    serveTransactions(backend.api, [
      charge('t2', DateTime(2026, 2, 15)),
      charge('t1', DateTime(2026, 1, 15)),
    ]);
    await tester.pumpWidget(
      routedPanelApp(
        probeRouter(SeriesDetailView(seriesId: series.id)),
        api: backend.api,
      ),
    );
    await tester.pumpAndSettle();

    expect(backend.api.callsTo('GET', '/transactions').single.query, {
      'page': '1',
      'limit': '200',
      'series_id': series.id,
    });
    final rows = find.descendant(
      of: find.byKey(const Key('seriesDetailOperations')),
      matching: find.byWidgetPredicate(
        (widget) => '${widget.key}'.contains('transactionRow-'),
      ),
    );
    expect(
      [for (final row in tester.widgetList(rows)) '${row.key}'],
      ["[<'transactionRow-t2'>]", "[<'transactionRow-t1'>]"],
    );

    await tester.ensureVisible(find.byKey(const Key('transactionRow-t1')));
    await tester.tap(find.byKey(const Key('transactionRow-t1')));
    await tester.pumpAndSettle();

    expect(
      probedLocation(tester.widget(find.byKey(const Key('routeProbe')))),
      '/transactions?operation=t1',
    );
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

  group('category from « Non catégorisé »', () {
    RecurringApi backend({String? categoryId}) => RecurringApi(
      FakeApi(),
      series: [testSeries(categoryId: categoryId)],
      categories: [testCategory()],
    );

    testWidgets(
      'picking a category from the keyboard files the subscription only',
      (tester) async {
        _useDesktopSurface(tester);
        final semantics = tester.ensureSemantics();
        final controller = backend();
        await tester.pumpWidget(_wrap(null, controller: controller));
        await _openFromList(tester);

        final label = find.byKey(const Key('seriesDetailCategory'));
        expect(
          find.bySemanticsLabel('Non catégorisé, choisir une catégorie'),
          findsOneWidget,
        );
        await tabTo(tester, label);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('categoryPickerItem-c1')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('categoryPickerList')), findsNothing);
        expect(label, findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('seriesDetailSummaryLine')),
            matching: find.text('Alimentation'),
          ),
          findsOneWidget,
        );
        expect(controller.api.lastBody('PATCH', '/recurring/s1'), {
          'category_id': 'c1',
        });
        // The subscription only: no operation and no rule is touched (the
        // operations block reads its charges, it writes none).
        expect(
          controller.api.calls.where(
            (call) =>
                call.method != 'GET' &&
                (call.path.startsWith('/transactions') ||
                    call.path.startsWith('/rules')),
          ),
          isEmpty,
        );
        // The list's row and « Modifier » read the new category too.
        final state = await ProviderScope.containerOf(
          tester.element(find.byType(SeriesDetailView)),
        ).read(subscriptionsControllerProvider.future);
        expect(state.series.single.categoryId, 'c1');
        await tester.tap(find.byKey(const Key('seriesDetailEdit')));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('seriesFormCategory')),
            matching: find.text('Alimentation'),
          ),
          findsOneWidget,
        );
        semantics.dispose();
      },
    );

    testWidgets('a refused category is said in a toast, nothing changes', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final controller = backend();
      controller.api.fail('PATCH', '/recurring/:id', code: 'CATEGORY_INVALID');
      await tester.pumpWidget(_wrap(null, controller: controller));
      await _openFromList(tester);

      await tester.tap(find.byKey(const Key('seriesDetailCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryPickerItem-c1')));
      await tester.pumpAndSettle();

      expect(
        find.text('Cette catégorie n’est plus disponible.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('seriesDetailCategory')), findsOneWidget);
    });

    testWidgets('a set category is changed through « Modifier » only', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(null, controller: backend(categoryId: 'c1')),
      );
      await _openFromList(tester);

      await tester.tap(find.text('Alimentation').first);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('categoryPickerList')), findsNothing);
    });
  });

  // The window widths the app is drawn and launched at: the 1440 frame, the
  // runner's 1280 default, and a narrow 1000.
}
