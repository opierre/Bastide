import 'dart:convert';

import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/session/current_user_provider.dart';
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

/// Hands the panel a fixed file instead of opening the native dialog.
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

Account _account(
  String id, {
  required String name,
  required String institution,
}) => Account(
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
  periodStart: DateTime(2026, 5, 1),
  periodEnd: DateTime(2026, 5, 31),
  transactionCount: 12,
  newCount: 12,
  duplicateCount: 0,
  status: ImportStatus.success,
  errorMessage: null,
  balanceMismatchMinor: null,
  balanceMismatchAsOf: null,
  importedAt: DateTime(2026, 6, 1, 9, 30),
);

const _bankCode = '99999';
const _statement = '0009876543';

/// A checking statement that names no bank (no `ORG`), only its bank code.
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
<BALAMT>250.00
<DTASOF>20260531
</LEDGERBAL>
</STMTRS></STMTTRNRS></BANKMSGSRSV1>
</OFX>
''');

Widget _wrap(FakeApi api) => ProviderScope(
  overrides: [
    apiClientProvider.overrideWithValue(api),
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
);

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _stageFile(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('importDropZone')));
  await tester.pumpAndSettle();
}

/// Lets the toast and the history highlight run out.
Future<void> _settleTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a statement naming only its bank code is filed into the '
      'account at that bank', (tester) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch);
    final api = imports.api
      ..reply('GET', '/banks', [
        {'bank_code': _bankCode, 'name': 'Banque Exemple'},
      ]);
    AccountsApi(
      api,
      accounts: [
        _account('a1', name: 'Compte joint', institution: 'Banque Exemple'),
        _account('a2', name: 'Courant', institution: 'Autre Banque'),
      ],
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _stageFile(tester);

    // The directory named the bank behind the code, which picked the account.
    expect(api.callsTo('GET', '/banks').single.query, {'bank_code': _bankCode});
    expect(
      find.byKey(const Key('importDetectedAccountBanner-$_statement')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('importSubmitButton-$_statement')));
    await tester.pump();
    await tester.pump();

    expect(imports.importCalls.single.accountId, 'a1');
    await _settleTimers(tester);
  });

  for (final (name, serveLookup) in <(String, void Function(FakeApi))>[
    ('an unknown code', (api) => api.reply('GET', '/banks', <Object>[])),
    ('a failed lookup', (api) => api.fail('GET', '/banks')),
  ]) {
    testWidgets('after $name, the new account keeps the bare bank code', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      final imports = ImportsApi(FakeApi(), importResult: _batch);
      serveLookup(imports.api);
      final accounts = AccountsApi(
        imports.api,
        accounts: [
          _account('a2', name: 'Courant', institution: 'Autre Banque'),
        ],
      );
      await tester.pumpWidget(_wrap(imports.api));
      await tester.pumpAndSettle();

      await _stageFile(tester);

      // Naming the bank is a courtesy: the file still proposes its account.
      expect(find.byKey(const Key('accountFormPrefillNote')), findsOneWidget);
      expect(find.text(_bankCode), findsOneWidget);

      await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
      await tester.pumpAndSettle();

      expect(accounts.created.single['institution'], _bankCode);
      expect(accounts.created.single['ofx_account_id'], _statement);
    });
  }
}
