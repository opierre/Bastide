import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/domain/series_preview.dart';
import 'package:bastide/features/recurring/presentation/add_charges_dialog.dart';
import 'package:bastide/features/recurring/presentation/series_detail.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';

PreviewTransaction _charge(
  String id,
  int month, {
  String label = 'PAYPAL *STREAMCO',
  String accountId = 'a1',
}) => PreviewTransaction(
  id: id,
  bookedDate: DateTime(2026, month, 15),
  amountMinor: -999,
  currency: 'EUR',
  label: label,
  accountId: accountId,
);

CandidatePage _page(
  List<PreviewTransaction> items, {
  int? total,
  int page = 1,
}) => CandidatePage(
  items: items,
  page: page,
  pageSize: 50,
  total: total ?? items.length,
);

/// The series' endpoints: its detail, the accounts, and the candidates the
/// picker pages through — [candidates] answers each `(query, page)`.
RecurringApi _backend({
  RecurringSeries? series,
  required CandidatePage Function(String? query, int page) candidates,
}) {
  final shown = series ?? testSeries(id: 's1', label: 'Streamco');
  return RecurringApi(
      FakeApi(),
      series: [shown],
      accounts: const [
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
      details: {shown.id: SeriesDetail(series: shown, occurrences: const [])},
    )
    ..api.on(
      'GET',
      '/recurring/s1/candidates',
      (call) => candidatePageJson(
        candidates(call.query?['q'], int.parse(call.query?['page'] ?? '1')),
      ),
    );
}

Future<void> _pumpDetail(
  WidgetTester tester, {
  required RecurringApi backend,
  Locale locale = const Locale('fr'),
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [apiClientProvider.overrideWithValue(backend.api)],
      child: MaterialApp(
        locale: locale,
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: AppBar(
            actions: const [SeriesDetailTopBarActions(seriesId: 's1')],
          ),
          body: const SeriesDetailView(seriesId: 's1'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPicker(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('seriesDetailMore')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('seriesDetailAddCharge')));
  await tester.pumpAndSettle();
}

void main() {
  final threeCharges = _page([
    _charge('c3', 5),
    _charge('c1', 3),
    _charge('c2', 4, label: 'CB BOULANGERIE DU PORT', accountId: 'a2'),
  ]);

  testWidgets('the picker adds the selected charges and closes', (
    tester,
  ) async {
    final backend = _backend(candidates: (_, _) => threeCharges);

    await _pumpDetail(tester, backend: backend);
    await _openPicker(tester);

    expect(find.text('Ajouter à « Streamco »'), findsOneWidget);
    expect(
      find.text(
        'Les opérations qui ne font partie d’aucune série, '
        'les plus proches en premier.',
      ),
      findsOneWidget,
    );
    expect(find.text('Revolut — Compte joint'), findsOneWidget);
    // Two lines, the account under the label: 48 px.
    expect(
      tester.getSize(find.byKey(const Key('chargePickerTick-c2'))).height,
      48,
    );

    await tester.tap(find.byKey(const Key('chargePickerTick-c3')));
    await tester.tap(find.byKey(const Key('chargePickerTick-c1')));
    await tester.pumpAndSettle();

    expect(find.text('Ajouter 2 opérations'), findsOneWidget);

    await tester.tap(find.byKey(const Key('chargePickerSave')));
    await tester.pumpAndSettle();

    final (seriesId, body) = backend.attached.single;
    expect(seriesId, 's1');
    // Oldest first, whatever order they were ticked in.
    expect(body['transaction_ids'], ['c1', 'c3']);
    expect(find.byType(AddChargesDialog), findsNothing);
  });

  testWidgets('the search asks the server, and keeps the ticks', (
    tester,
  ) async {
    final backend = _backend(
      candidates: (query, _) => query == 'boul'
          ? _page([
              _charge(
                'c2',
                4,
                label: 'CB BOULANGERIE DU PORT',
                accountId: 'a2',
              ),
            ])
          : threeCharges,
    );

    await _pumpDetail(tester, backend: backend);
    await _openPicker(tester);
    await tester.tap(find.byKey(const Key('chargePickerTick-c3')));
    await tester.enterText(find.byKey(const Key('chargePickerSearch')), 'boul');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chargePickerTick-c3')), findsNothing);
    expect(find.byKey(const Key('chargePickerTick-c2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('chargePickerTick-c2')));
    await tester.tap(find.byKey(const Key('chargePickerSave')));
    await tester.pumpAndSettle();

    expect(backend.attached.single.$2['transaction_ids'], ['c2', 'c3']);
  });

  testWidgets('« Afficher plus » appends the next page', (tester) async {
    final backend = _backend(
      candidates: (_, page) => page == 1
          ? _page([_charge('c3', 5)], total: 2)
          : _page([_charge('c1', 3)], total: 2, page: 2),
    );

    await _pumpDetail(tester, backend: backend);
    await _openPicker(tester);
    await tester.tap(find.byKey(const Key('chargePickerLoadMore')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chargePickerTick-c3')), findsOneWidget);
    expect(find.byKey(const Key('chargePickerTick-c1')), findsOneWidget);
    expect(find.byKey(const Key('chargePickerLoadMore')), findsNothing);
  });
}
