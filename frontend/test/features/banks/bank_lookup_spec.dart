import 'dart:convert';

import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/auth/application/current_user_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/imports/application/imports_controller.dart';
import 'package:bastide/features/imports/domain/import_batch.dart';
import 'package:bastide/features/imports/presentation/imports_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
import '../../support/imports_api.dart';

// The banks directory, seen from where the user meets it: a statement that
// names no bank, only its bank code, which `/banks` resolves to a name.

class _Picker extends ImportFilePicker {
  const _Picker(this.file);

  final PickedImportFile file;

  @override
  Future<PickedImportFile?> pick() async => file;
}

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

Account _account(String id, String name, String institution) => Account(
  id: id,
  name: name,
  type: AccountType.checking,
  institution: institution,
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

final _batch = ImportBatch(
  id: 'b1',
  accountId: 'a1',
  sourceFormat: ImportFormat.ofx,
  fileName: 'releve.ofx',
  fileHash: 'hash-1',
  periodStart: DateTime(2026, 2, 1),
  periodEnd: DateTime(2026, 2, 28),
  transactionCount: 7,
  newCount: 7,
  duplicateCount: 0,
  status: ImportStatus.success,
  errorMessage: null,
  balanceMismatchMinor: null,
  balanceMismatchAsOf: null,
  importedAt: DateTime(2026, 3, 1, 9),
);

const _bankCode = '99871';
const _statement = '0000004821';

/// A checking statement with no `<ORG>`: only its `BANKID` says which bank.
final _ofxBytes = utf8.encode('''
<OFX>
<BANKMSGSRSV1><STMTTRNRS><STMTRS>
<CURDEF>EUR
<BANKACCTFROM>
<BANKID>$_bankCode
<ACCTID>$_statement
<ACCTTYPE>CHECKING
</BANKACCTFROM>
<LEDGERBAL>
<BALAMT>310.00
<DTASOF>20260228
</LEDGERBAL>
</STMTRS></STMTTRNRS></BANKMSGSRSV1>
</OFX>
''');

/// The imports panel over [accounts], with the file already picked.
Future<({ImportsApi imports, AccountsApi accounts})> _stage(
  WidgetTester tester, {
  required List<Account> accounts,
  required void Function(FakeApi api) banks,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final imports = ImportsApi(FakeApi(), importResult: _batch);
  final accountsApi = AccountsApi(imports.api, accounts: accounts);
  banks(imports.api);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(imports.api),
        currentUserProvider.overrideWithValue(_user),
        importFilePickerProvider.overrideWithValue(
          _Picker(PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes)),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: ImportsScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('importDropZone')));
  await tester.pumpAndSettle();
  return (imports: imports, accounts: accountsApi);
}

void main() {
  testWidgets('a statement naming only its bank code goes to the account at '
      'that bank', (tester) async {
    final (:imports, accounts: _) = await _stage(
      tester,
      accounts: [
        _account('a1', 'Compte joint', 'Banque Exemple'),
        _account('a2', 'Compte perso', 'Autre Banque'),
      ],
      banks: (api) => api.reply('GET', '/banks', [
        {'bank_code': _bankCode, 'name': 'Banque Exemple'},
      ]),
    );

    expect(imports.api.callsTo('GET', '/banks').single.query, {
      'bank_code': _bankCode,
    });
    expect(
      find.byKey(const Key('importDetectedAccountBanner-$_statement')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('importSubmitButton-$_statement')));
    await tester.pump();
    await tester.pump();

    expect(imports.importCalls.single.accountId, 'a1');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  final lookups = <String, void Function(FakeApi)>{
    'an unknown code': (api) => api.reply('GET', '/banks', <Object>[]),
    'a directory that does not answer': (api) => api.fail('GET', '/banks'),
  };
  for (final MapEntry(key: reason, value: lookup) in lookups.entries) {
    testWidgets('a bank code the directory cannot name ($reason) still lets '
        'the user create the account, under the bare code', (tester) async {
      final (imports: _, :accounts) = await _stage(
        tester,
        accounts: [_account('a2', 'Compte perso', 'Autre Banque')],
        banks: lookup,
      );

      // The form opens prefilled, the code standing in for the bank's name.
      expect(find.byKey(const Key('accountFormPrefillNote')), findsOneWidget);
      expect(find.text(_bankCode), findsOneWidget);

      await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
      await tester.pumpAndSettle();

      expect(accounts.created.single['institution'], _bankCode);
    });
  }
}
