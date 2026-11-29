import 'package:bastide/core/widgets/app_modal.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/account_archive.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';

final _account = Account(
  id: 'acc-1',
  name: 'Compte joint',
  type: AccountType.checking,
  institution: 'Banque Exemple',
  currency: 'EUR',
  openingBalanceMinor: 125000,
  balanceMinor: 125000,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

Widget _wrap(AccountsApi backend, List<bool> results) => ProviderScope(
  overrides: [apiClientProvider.overrideWithValue(backend.api)],
  child: MaterialApp(
    locale: const Locale('fr'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () async =>
              results.add(await confirmArchiveAccount(context, ref, _account)),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('« Archiver » archives the account and resolves true', (
    tester,
  ) async {
    final backend = AccountsApi(FakeApi(), accounts: [_account]);
    final results = <bool>[];
    await tester.pumpWidget(_wrap(backend, results));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('accountArchiveConfirmButton')));
    await tester.pumpAndSettle();

    expect(backend.archived, ['acc-1']);
    expect(results, [true]);
    expect(find.byType(AppModal), findsNothing);
  });
}
