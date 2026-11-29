import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/series_form_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';

const _account = SeriesAccount(
  id: 'a1',
  name: 'Compte courant',
  institution: 'BNP',
  currency: 'EUR',
);

/// The series the form edits, and the account it is shown on.
RecurringApi _backend() => RecurringApi(
  FakeApi(),
  series: [testSeries(id: 's1', label: 'Netflix')],
  accounts: const [_account],
);

Widget _wrap({required RecurringApi controller, RecurringSeries? initial}) {
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(controller.api)],
    child: MaterialApp(
      locale: const Locale('fr'),
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SeriesFormModal(
          initial: initial ?? testSeries(id: 's1', label: 'Netflix'),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('saving stores the amount as a signed outflow', (tester) async {
    final controller = _backend();
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('seriesFormName')),
      'Basic-Fit',
    );
    // Typed the way the user reads a price — the sign is this form's own
    // statement that a subscription leaves the account.
    await tester.enterText(find.byKey(const Key('seriesFormAmount')), '29,99');
    await tester.tap(find.byKey(const Key('seriesFormSubmit')));
    await tester.pumpAndSettle();

    final (seriesId, body) = controller.patched.single;
    expect(seriesId, 's1');
    expect(body['label'], 'Basic-Fit');
    expect(body['expected_amount_minor'], -2999);
  });

  testWidgets('a name and a positive amount are both required', (tester) async {
    final controller = _backend();
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('seriesFormName')), ' ');
    await tester.enterText(find.byKey(const Key('seriesFormAmount')), '0');
    await tester.tap(find.byKey(const Key('seriesFormSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Donnez un nom à ce paiement.'), findsOneWidget);
    expect(find.text('Saisissez un montant supérieur à zéro.'), findsOneWidget);
    expect(controller.patched, isEmpty);
  });

  testWidgets('a refused save is stated inline and leaves the form open', (
    tester,
  ) async {
    final controller = _backend();
    controller.api.fail(
      'PATCH',
      '/recurring/:id',
      code: 'RECURRING_SERIES_NOT_FOUND',
      message: 'gone',
    );
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('seriesFormSubmit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('appModalSaveError')), findsOneWidget);
    expect(find.byKey(const Key('seriesFormName')), findsOneWidget);
  });
}
