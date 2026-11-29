import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/settlement_rule_dialog.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart' hide accountJson;
import '../../support/fake_api.dart';
import '../../support/auth_api.dart';
import '../../support/settings_api.dart';
import '../../support/fake_backend.dart';
import 'account_overview_fixtures.dart';

/// The backend the whole app runs on here: the accounts, each overview, and
/// no transaction.
AccountsApi _backend(List<Account> accounts) {
  final backend = AccountsApi(FakeApi(), accounts: accounts);
  backend.api.on(
    'GET',
    '/accounts/:id/overview',
    (call) => call.params['id'] == 'card-1'
        ? cardOverviewJson()
        : checkingOverviewJson(),
  );
  backend.api.on(
    'GET',
    '/transactions',
    (_) => {
      'items': <Object>[],
      'page': 1,
      'page_size': 50,
      'total': 0,
      'net_minor': 0,
    },
  );
  backend.api.reply('GET', '/auth/me', {'user': userJson(_user)});
  serveSettings(backend.api);
  return backend;
}

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

void main() {
  testWidgets('an account card opens its detail inside « Comptes »', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendControllerProvider.overrideWith(ReadyBackendController.new),
          tokenStoreProvider.overrideWithValue(
            MemoryTokenStore()..token = 'tok-1',
          ),
          apiClientProvider.overrideWithValue(
            _backend([accountFrom(accountJson())]).api,
          ),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptes'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('accountRow-acc-1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('screen-account-detail')), findsOneWidget);
    // The top bar names the account, under a link back to the list…
    expect(
      find.descendant(
        of: find.byKey(const Key('accountDetailTitle')),
        matching: find.text('Compte courant'),
      ),
      findsOneWidget,
    );
    // …and the sidebar keeps « Comptes » selected.
    final comptes = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('nav/accounts')),
        matching: find.text('Comptes'),
      ),
    );
    expect(comptes.style!.fontWeight, FontWeight.w500);

    // The « Comptes / » crumb leads back.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('accountDetailTitle')),
        matching: find.textContaining('Comptes'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('screen-accounts')), findsOneWidget);
  });

  group('top bar actions', () {
    Future<AccountsApi> openDetail(
      WidgetTester tester, {
      required String accountId,
    }) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final accounts = _backend([
        accountFrom(accountJson()),
        accountFrom(cardOverviewJson()['account'] as Map<String, dynamic>),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendControllerProvider.overrideWith(ReadyBackendController.new),
            tokenStoreProvider.overrideWithValue(
              MemoryTokenStore()..token = 'tok-1',
            ),
            apiClientProvider.overrideWithValue(accounts.api),
          ],
          child: const BastideApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comptes'));
      await tester.pumpAndSettle();
      // A linked card has no tile of its own: it opens from the account it is
      // settled from.
      if (accountId == 'card-1') {
        await tester.tap(find.byKey(const Key('accountRow-acc-1')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('accountDetailLinkedCard-card-1')),
        );
      } else {
        await tester.tap(find.byKey(Key('accountRow-$accountId')));
      }
      await tester.pumpAndSettle();
      return accounts;
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('accountDetailMore')));
      await tester.pumpAndSettle();
    }

    testWidgets('archiving asks first, then leaves for the list', (
      tester,
    ) async {
      final accounts = await openDetail(tester, accountId: 'acc-1');

      await openMenu(tester);
      await tester.tap(find.byKey(const Key('accountDetailArchive')));
      await tester.pumpAndSettle();

      expect(find.text('Archiver ce compte ?'), findsOneWidget);
      expect(accounts.archived, isEmpty);

      await tester.tap(find.byKey(const Key('accountArchiveConfirmButton')));
      await tester.pumpAndSettle();

      expect(accounts.archived, ['acc-1']);
      expect(find.byKey(const Key('screen-accounts')), findsOneWidget);
    });

    testWidgets('a card edits its settlement rule from the page', (
      tester,
    ) async {
      await openDetail(tester, accountId: 'card-1');

      await tester.tap(find.byKey(const Key('accountDetailEditRule')));
      await tester.pumpAndSettle();

      expect(find.byType(SettlementRuleDialog), findsOneWidget);
    });
  });
}
