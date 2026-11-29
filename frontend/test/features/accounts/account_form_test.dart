import 'package:bastide/core/session/current_user_provider.dart';
import 'package:bastide/features/accounts/application/accounts_controller.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/account_form.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_accounts_controller.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

Widget _wrap({
  required FakeAccountsController controller,
  Account? initial,
  AccountPrefill? prefill,
}) {
  return ProviderScope(
    overrides: [
      accountsControllerProvider.overrideWith(() => controller),
      currentUserProvider.overrideWithValue(_user),
    ],
    child: MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: AccountForm(initial: initial, prefill: prefill),
        ),
      ),
    ),
  );
}

Account _checking({
  String id = 'checking-1',
  String institution = 'BNP Paribas',
}) => Account(
  id: id,
  name: 'Courant',
  type: AccountType.checking,
  institution: institution,
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

void main() {
  testWidgets(
    'submitting the create form calls the controller with the chosen values',
    (tester) async {
      final controller = FakeAccountsController();
      await tester.pumpWidget(_wrap(controller: controller));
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

      expect(controller.createCalls, hasLength(1));
      final call = controller.createCalls.single;
      expect(call.name, 'Compte courant');
      expect(call.institution, 'BNP Paribas');
      expect(call.type, AccountType.savings);
      expect(call.openingBalanceMinor, 123456);
    },
  );

  testWidgets('a card statement left as proposed creates a deferred card', (
    tester,
  ) async {
    final controller = FakeAccountsController(
      initialAccounts: [
        _checking(id: 'other-bank'),
        _checking(id: 'same-bank', institution: 'BOURSORAMA BANQUE'),
      ],
    );
    await tester.pumpWidget(
      _wrap(
        controller: controller,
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

    expect(controller.createCalls.single.type, AccountType.deferredCard);
    // The only current account at the card's bank is the obvious payer.
    expect(controller.createCalls.single.settlementAccountId, 'same-bank');
  });

  testWidgets('a card the form cannot place asks for its settlement account', (
    tester,
  ) async {
    final controller = FakeAccountsController(
      initialAccounts: [
        _checking(id: 'a', institution: 'LCL'),
        _checking(id: 'b', institution: 'Société Générale'),
      ],
    );
    await tester.pumpWidget(
      _wrap(
        controller: controller,
        prefill: const AccountPrefill(
          name: 'Carte ••9876',
          institution: 'BOURSORAMA BANQUE',
          balanceMinor: 0,
          isCardStatement: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
    await tester.pumpAndSettle();

    expect(controller.createCalls, isEmpty);
    expect(find.text('Choisissez le compte prélevé.'), findsOneWidget);

    // The card fields sit under the institution, below the fold of the
    // test window: the body scrolls to them.
    await tester.ensureVisible(find.byKey(const Key('accountSettlementField')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('accountSettlementField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courant · LCL').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
    await tester.pumpAndSettle();

    expect(controller.createCalls.single.settlementAccountId, 'a');
  });

  testWidgets(
    'a statement-declared currency outranks the profile, and is sent on',
    (tester) async {
      // The file says its figures are in dollars; the profile still says EUR.
      // The statement wins — it is describing this account, where the profile is
      // only the default for an account nothing declares a currency for.
      final controller = FakeAccountsController();
      await tester.pumpWidget(
        _wrap(
          controller: controller,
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

      expect(controller.createCalls.single.currency, 'USD');
    },
  );

  group('proposal v6 (m-accounts)', () {
    final card = Account(
      id: 'card-1',
      name: 'Carte Voyage',
      type: AccountType.deferredCard,
      institution: 'Banque Exemple',
      currency: 'EUR',
      settlementAccountId: 'checking-1',
      openingBalanceMinor: -31240,
      balanceMinor: -31240,
      archived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    testWidgets('choosing « Crédit » turns the card into a credit account', (
      tester,
    ) async {
      final controller = FakeAccountsController(
        initialAccounts: [_checking(), card],
      );
      await tester.pumpWidget(_wrap(controller: controller, initial: card));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('accountCardDebitCredit')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('accountCardDebitField')), findsNothing);
      expect(find.byKey(const Key('accountSettlementField')), findsNothing);
      await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
      await tester.pumpAndSettle();
      expect(controller.updateCalls.single.type, AccountType.credit);
      expect(controller.updateCalls.single.settlementAccountId, isNull);
    });

    testWidgets('typed input asks before it is dropped', (tester) async {
      await tester.pumpWidget(_wrap(controller: FakeAccountsController()));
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
      final controller = FakeAccountsController()
        ..errorOnCreate = Exception('boom');
      await tester.pumpWidget(_wrap(controller: controller));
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
