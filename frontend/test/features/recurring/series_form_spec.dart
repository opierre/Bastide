import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/series_form_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';
import '../../support/pump_panel.dart';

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
  return panelApp(
    Scaffold(
      body: SeriesFormModal(
        initial: initial ?? testSeries(id: 's1', label: 'Netflix'),
      ),
    ),
    api: controller.api,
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
  testWidgets('a value the user set can be handed back to detection', (
    tester,
  ) async {
    final pinned = testSeries(
      id: 's1',
      expectedAmountMinor: -1899,
      amountSetByUser: true,
    );
    final controller = RecurringApi(
      FakeApi(),
      series: [pinned],
      accounts: const [_account],
    );
    // Detection runs before the answer and writes the amount it sees.
    controller.api.on(
      'PATCH',
      '/recurring/:id',
      (call) => {
        ...seriesJson(pinned),
        ...call.json,
        'expected_amount_minor': -1549,
      },
    );
    await tester.pumpWidget(_wrap(controller: controller, initial: pinned));
    await tester.pumpAndSettle();
    expect(find.text('Fixé par vous'), findsOneWidget);

    await tester.tap(find.byKey(const Key('seriesFormAmountUseDetected')));
    await tester.pumpAndSettle();

    expect(controller.patched.single.$2, {'amount_set_by_user': false});
    final amount = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('seriesFormAmount')),
        matching: find.byType(EditableText),
      ),
    );
    expect(amount.controller.text, '15,49');
    expect(find.text('Fixé par vous'), findsNothing);
    expect(find.byKey(const Key('seriesFormCadenceUseDetected')), findsNothing);
  });

  testWidgets('a declared series has nothing to hand back', (tester) async {
    final declared = testSeries(
      id: 's1',
      isManual: true,
      amountSetByUser: true,
      cadenceSetByUser: true,
    );
    final controller = RecurringApi(
      FakeApi(),
      series: [declared],
      accounts: const [_account],
    );
    await tester.pumpWidget(_wrap(controller: controller, initial: declared));
    await tester.pumpAndSettle();

    expect(find.text('Fixé par vous'), findsNothing);
  });
}
