import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/account_form.dart';
import 'package:bastide/features/auth/application/current_user_provider.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
import '../../support/pump_panel.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

Widget _wrap({
  required AccountsApi backend,
  Account? initial,
  AccountPrefill? prefill,
}) {
  return panelApp(
    Scaffold(
      body: Center(
        child: AccountForm(initial: initial, prefill: prefill),
      ),
    ),
    api: backend.api,
    overrides: [currentUserProvider.overrideWithValue(_user)],
  );
}

Account _checking({
  String id = 'checking-1',
  String institution = 'BNP Paribas',
  int openingBalanceMinor = 0,
  bool balanceDeclared = false,
}) => Account(
  id: id,
  name: 'Courant',
  type: AccountType.checking,
  institution: institution,
  currency: 'EUR',
  openingBalanceMinor: openingBalanceMinor,
  balanceMinor: 0,
  balanceDeclared: balanceDeclared,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

void main() {
  testWidgets(
    'submitting the create form calls the controller with the chosen values',
    (tester) async {
      final backend = AccountsApi(FakeApi());
      await tester.pumpWidget(_wrap(backend: backend));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('accountNameField')),
        'Compte courant',
      );
      await tester.enterText(
        find.byKey(const Key('accountInstitutionField')),
        'BNP Paribas',
      );
      await tester.enterText(
        find.byKey(const Key('accountOpeningBalanceField')),
        '1234,56',
      );

      await tester.tap(find.byKey(const Key('accountTypeField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Épargne').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
      await tester.pumpAndSettle();

      expect(backend.created.single, {
        'name': 'Compte courant',
        'type': 'savings',
        'institution': 'BNP Paribas',
        'opening_balance_minor': 123456,
      });
    },
  );

  testWidgets('a card statement left as proposed creates a deferred card', (
    tester,
  ) async {
    final backend = AccountsApi(
      FakeApi(),
      accounts: [
        _checking(id: 'other-bank'),
        _checking(id: 'same-bank', institution: 'BOURSORAMA BANQUE'),
      ],
    );
    await tester.pumpWidget(
      _wrap(
        backend: backend,
        prefill: const AccountPrefill(
          name: 'Carte ••9876',
          institution: 'BOURSORAMA BANQUE',
          type: AccountType.deferredCard,
          balanceMinor: 0,
          isCardStatement: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
    await tester.pumpAndSettle();

    expect(backend.created.single['type'], 'deferred_card');
    // The only current account at the card's bank is the obvious payer.
    expect(backend.created.single['settlement_account_id'], 'same-bank');
  });

  testWidgets(
    'a statement-declared currency outranks the profile, and is sent on',
    (tester) async {
      // The file says its figures are in dollars; the profile still says EUR.
      // The statement wins — it is describing this account, where the profile is
      // only the default for an account nothing declares a currency for.
      final backend = AccountsApi(FakeApi());
      await tester.pumpWidget(
        _wrap(
          backend: backend,
          prefill: const AccountPrefill(
            name: 'Courant ••4567',
            institution: 'Chase',
            balanceMinor: 123456,
            currency: 'USD',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The balance is the statement's too, so it states rather than asks — the
      // currency rides on the read-only plate the same way.
      expect(find.text('USD'), findsOneWidget);
      expect(find.text('EUR'), findsNothing);

      await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
      await tester.pumpAndSettle();

      expect(backend.created.single['currency'], 'USD');
    },
  );

  testWidgets(
    'the balance unit ends 10 px before the field edge, editable or not',
    (tester) async {
      for (final prefill in [
        null,
        const AccountPrefill(name: 'Courant', balanceMinor: 123456),
      ]) {
        await tester.pumpWidget(
          _wrap(backend: AccountsApi(FakeApi()), prefill: prefill),
        );
        await tester.pumpAndSettle();

        final field = find.byKey(const Key('accountOpeningBalanceField'));
        final unit = find.descendant(of: field, matching: find.text('EUR'));
        expect(tester.getRect(field).right - tester.getRect(unit).right, 10);
      }
    },
  );

  testWidgets('an account whose statements declare its balance is renamed '
      'without asking for an opening balance', (tester) async {
    final account = _checking(
      openingBalanceMinor: 54000,
      balanceDeclared: true,
    );
    final backend = AccountsApi(FakeApi(), accounts: [account]);
    await tester.pumpWidget(_wrap(backend: backend, initial: account));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accountOpeningBalanceField')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('accountNameField')),
      'Compte joint',
    );
    await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
    await tester.pumpAndSettle();

    final (id, body) = backend.patched.single;
    expect(id, account.id);
    expect(body['name'], 'Compte joint');
    expect(body['opening_balance_minor'], 54000);
  });

  group('app mockup (m-accounts)', () {
    testWidgets('typed input asks before it is dropped', (tester) async {
      await tester.pumpWidget(_wrap(backend: AccountsApi(FakeApi())));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('accountNameField')),
        'Compte joint',
      );
      // The frame learns the form is dirty on the next frame.
      await tester.pump();
      await tester.tap(find.byKey(const Key('accountFormCancelButton')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('appModalDiscard')), findsOneWidget);
    });

    testWidgets('a failed save shows the error at the top, input kept', (
      tester,
    ) async {
      final backend = AccountsApi(FakeApi());
      backend.api.fail('POST', '/accounts');
      await tester.pumpWidget(_wrap(backend: backend));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('accountNameField')),
        'Compte joint',
      );
      await tester.enterText(
        find.byKey(const Key('accountInstitutionField')),
        'Banque Exemple',
      );
      await tester.enterText(
        find.byKey(const Key('accountOpeningBalanceField')),
        '1250',
      );
      await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('appModalSaveError')), findsOneWidget);
      expect(find.text('Compte joint'), findsOneWidget);
    });
  });
}
