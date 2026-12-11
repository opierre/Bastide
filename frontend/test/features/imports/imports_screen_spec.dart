import 'dart:convert';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/motion/row_arrival.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/domain/card_settlement_status.dart';
import 'package:bastide/features/auth/application/current_user_provider.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/imports/application/imports_controller.dart';
import 'package:bastide/features/imports/domain/import_batch.dart';
import 'package:bastide/features/imports/presentation/imports_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/accounts_api.dart';
import '../../support/fake_api.dart';
import '../../support/imports_api.dart';
import '../../support/pump_panel.dart';

/// Hands the panel a fixed file instead of opening the native dialog.
class FakeImportFilePicker extends ImportFilePicker {
  const FakeImportFilePicker(this.file);

  final PickedImportFile file;

  @override
  Future<PickedImportFile?> pick() async => file;
}

/// Hands the panel [files] one after the other, one per pick.
class _SequencePicker extends ImportFilePicker {
  _SequencePicker(this.files);

  final List<PickedImportFile> files;
  var _next = 0;

  @override
  Future<PickedImportFile?> pick() async => files[_next++];
}

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'Boursorama',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

ImportBatch _batch({
  String id = 'b1',
  String accountId = 'a1',
  ImportFormat format = ImportFormat.ofx,
  String fileName = 'releve.ofx',
  int newCount = 42,
  int duplicateCount = 3,
  int? balanceMismatchMinor,
  DateTime? balanceMismatchAsOf,
}) => ImportBatch(
  id: id,
  accountId: accountId,
  sourceFormat: format,
  fileName: fileName,
  fileHash: 'hash-1',
  periodStart: DateTime(2026, 5, 1),
  periodEnd: DateTime(2026, 5, 31),
  transactionCount: newCount + duplicateCount,
  newCount: newCount,
  duplicateCount: duplicateCount,
  status: ImportStatus.success,
  errorMessage: null,
  balanceMismatchMinor: balanceMismatchMinor,
  balanceMismatchAsOf: balanceMismatchAsOf,
  importedAt: DateTime(2026, 6, 1, 9, 30),
);

/// An OFX statement declaring a Boursorama checking account ending 4567, and
/// the balance that account closed the period at.
final _ofxBytes = utf8.encode('''
<OFX>
<SIGNONMSGSRSV1><SONRS><FI><ORG>BOURSORAMA BANQUE
</FI></SONRS></SIGNONMSGSRSV1>
<BANKMSGSRSV1><STMTTRNRS><STMTRS>
<CURDEF>EUR
<BANKACCTFROM>
<BANKID>40618
<ACCTID>0001234567
<ACCTTYPE>CHECKING
</BANKACCTFROM>
<LEDGERBAL>
<BALAMT>1234.56
<DTASOF>20260131
</LEDGERBAL>
</STMTRS></STMTTRNRS></BANKMSGSRSV1>
</OFX>
''');

/// [_ofxBytes] with its `BALAMT` replaced by [balance], as the bank wrote it.
List<int> _ofxWithBalance(String balance) =>
    utf8.encode(utf8.decode(_ofxBytes).replaceFirst('1234.56', balance));

/// An account at another bank, so a statement for 4567 matches nothing.
final _otherBankAccount = Account(
  id: 'a2',
  name: 'Compte BNP',
  type: AccountType.checking,
  institution: 'BNP Paribas',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// A card statement: a `CCACCTFROM` block, which carries no `ACCTTYPE`.
final _cardOfxBytes = utf8.encode('''
<OFX>
<SIGNONMSGSRSV1><SONRS><FI><ORG>BOURSORAMA BANQUE
</FI></SONRS></SIGNONMSGSRSV1>
<CREDITCARDMSGSRSV1><CCSTMTTRNRS><CCSTMTRS>
<CURDEF>EUR
<CCACCTFROM>
<ACCTID>5555444433339876
</CCACCTFROM>
<LEDGERBAL>
<BALAMT>-452.10
<DTASOF>20260131
</LEDGERBAL>
</CCSTMTRS></CCSTMTTRNRS></CREDITCARDMSGSRSV1>
</OFX>
''');

Widget _wrap({
  required ImportsApi imports,
  required PickedImportFile file,
  ImportFilePicker? picker,
  AccountsApi? accounts,
  List<Account>? accountList,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  List<CardSettlementIssue> settlements = const [],
  Duration? Function(int retryCount, Object error)? retry,
}) {
  accounts ??= AccountsApi(
    imports.api,
    accounts: accountList ?? [_account],
    settlements: settlements,
  );
  return panelApp(
    const Scaffold(body: ImportsScreen()),
    api: imports.api,
    locale: locale,
    theme: theme,
    retry: retry,
    overrides: [
      currentUserProvider.overrideWithValue(_user),
      importFilePickerProvider.overrideWithValue(
        picker ?? FakeImportFilePicker(file),
      ),
    ],
  );
}

/// The panel is drawn for the 1440×900 desktop frame the design targets.
void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The line of the single checking statement in [_ofxBytes].
const _statement = '0001234567';
const _submit = Key('importSubmitButton-$_statement');

VoidCallback? _onPressed(WidgetTester tester, Key key) => switch (tester.widget(
  find.byKey(key),
)) {
  PrimaryButton(:final onPressed) || AppButton(:final onPressed) => onPressed,
  final other => throw StateError('not a button: $other'),
};

/// Lets the toast and the history highlight run out, so no timer outlives
/// the test.
Future<void> _settleTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

/// The strength of a history row's highlight, from 0 to 1; null when the row
/// never arrived.
double? _highlightOf(WidgetTester tester, String id) {
  final arrival = find.ancestor(
    of: find.byKey(Key('importBatchRow-$id'), skipOffstage: false),
    matching: find.byType(RowArrival, skipOffstage: false),
  );
  // An arrived row is wrapped in its fade, then its tint.
  final fade = find.descendant(
    of: arrival,
    matching: find.byType(Opacity, skipOffstage: false),
  );
  if (fade.evaluate().isEmpty) return null;
  final tint = find.descendant(
    of: fade.first,
    matching: find.byType(DecoratedBox, skipOffstage: false),
  );
  final color =
      (tester.widget<DecoratedBox>(tint.first).decoration as BoxDecoration)
          .color!;
  return color.a / AppColors.dark.accentSoft.a;
}

Future<void> _stageFile(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('importDropZone')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an OFX file imports in one step and confirms with a toast', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch());
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
      ),
    );
    await tester.pumpAndSettle();

    await _stageFile(tester);
    expect(
      find.byKey(const Key('importStagedFileName-$_statement')),
      findsOneWidget,
    );
    // The drop target stays, ready for the next statement.
    expect(find.byKey(const Key('importDropZone')), findsOneWidget);

    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.pump();

    expect(imports.importCalls, hasLength(1));
    expect(find.byKey(const Key('appToast')), findsOneWidget);
    expect(
      find.text('42 nouvelles opérations · 3 doublons ignorés'),
      findsOneWidget,
    );
    // The line leaves and the batch tops the history, highlighted.
    expect(
      find.byKey(const Key('importStagedFileName-$_statement')),
      findsNothing,
    );
    expect(_highlightOf(tester, 'b1'), greaterThan(0));

    await _settleTimers(tester);
    expect(_highlightOf(tester, 'b1'), 0);
    expect(find.byKey(const Key('appToast')), findsNothing);
  });

  testWidgets('an import over a history that failed to load re-reads it', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final older = _batch(id: 'b0', fileName: 'ancien.ofx');
    final imports = ImportsApi(
      FakeApi(),
      batches: [older],
      importResult: _batch(),
    );
    // The first read of the history fails; later ones answer.
    imports.api.on('GET', '/imports', (_) {
      if (imports.api.callsTo('GET', '/imports').length == 1) {
        throw const ApiFailure(code: 'INTERNAL_ERROR', message: 'boom');
      }
      return imports.history;
    });
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
        retry: (_, _) => null,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('importHistoryErrorText')), findsOneWidget);

    await _stageFile(tester);
    await tester.tap(find.byKey(_submit));
    await _settleTimers(tester);

    // The whole history, not the new batch alone.
    expect(imports.api.callsTo('GET', '/imports'), hasLength(2));
    expect(find.byKey(const Key('importBatchRow-b1')), findsOneWidget);
    expect(find.byKey(const Key('importBatchRow-b0')), findsOneWidget);
  });

  testWidgets('a failed import is confirmed as changing nothing', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final failed = ImportBatch(
      id: 'b9',
      accountId: 'a1',
      sourceFormat: ImportFormat.ofx,
      fileName: 'releve.ofx',
      fileHash: 'hash-9',
      periodStart: DateTime(2026, 5, 1),
      periodEnd: DateTime(2026, 5, 31),
      transactionCount: 0,
      newCount: 0,
      duplicateCount: 0,
      status: ImportStatus.failed,
      errorMessage: 'bad header',
      balanceMismatchMinor: null,
      balanceMismatchAsOf: null,
      importedAt: DateTime(2026, 6, 1, 9, 30),
    );
    await tester.pumpWidget(
      _wrap(
        imports: ImportsApi(FakeApi(), importResult: failed),
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
      ),
    );
    await tester.pumpAndSettle();
    await _stageFile(tester);
    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.pump();

    final toast = find.byKey(const Key('appToast'));
    expect(
      find.descendant(
        of: toast,
        matching: find.text('Fichier illisible. Rien n’a été modifié.'),
      ),
      findsOneWidget,
    );
    await _settleTimers(tester);
  });

  testWidgets('an ambiguous statement asks, and imports into what was picked', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch());
    final other = Account(
      id: 'a2',
      name: 'Compte joint',
      type: AccountType.checking,
      institution: 'Boursorama',
      currency: 'EUR',
      openingBalanceMinor: 0,
      balanceMinor: 0,
      archived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        // Two checking accounts at the bank the statement names, and nothing in
        // the file to separate them — the one case the file can't settle alone.
        accountList: [_account, other],
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
      ),
    );
    await tester.pumpAndSettle();

    await _stageFile(tester);

    expect(
      find.byKey(const Key('importAmbiguousAccountBanner-$_statement')),
      findsOneWidget,
    );
    expect(find.text('Plusieurs comptes correspondent'), findsOneWidget);
    // Nothing has named a destination, so there is nothing to import yet.
    expect(_onPressed(tester, _submit), isNull);

    await tester.tap(
      find.byKey(const Key('importAmbiguousAccountField-$_statement')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compte joint').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.pump();

    expect(imports.importCalls.single.accountId, 'a2');
    await _settleTimers(tester);
  });

  testWidgets(
    'a savings statement never lands in the bank\'s checking account',
    (tester) async {
      _useDesktopSurface(tester);
      final savingsOfx = utf8.encode(
        utf8
            .decode(_ofxBytes)
            .replaceFirst('0001234567', '0007654321')
            .replaceFirst('CHECKING', 'SAVINGS'),
      );
      const statement = '0007654321';
      const submit = Key('importSubmitButton-$statement');

      // The bank's only account is a checking one, of another type: the panel
      // asks rather than recognising it.
      final imports = ImportsApi(FakeApi(), importResult: _batch());
      await tester.pumpWidget(
        _wrap(
          imports: imports,
          file: PickedImportFile(name: 'livret.ofx', bytes: savingsOfx),
        ),
      );
      await tester.pumpAndSettle();
      await _stageFile(tester);

      expect(
        find.byKey(const Key('importAmbiguousAccountBanner-$statement')),
        findsOneWidget,
      );
      expect(find.text('Compte reconnu'), findsNothing);
      expect(_onPressed(tester, submit), isNull);
      expect(imports.importCalls, isEmpty);

      // Bound to another bank account number, it is not even a candidate.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _wrap(
          imports: ImportsApi(FakeApi(), importResult: _batch()),
          accountList: [_bound(_account, _statement)],
          file: PickedImportFile(name: 'livret.ofx', bytes: savingsOfx),
        ),
      );
      await tester.pumpAndSettle();
      await _stageFile(tester);

      expect(find.byKey(const Key('accountFormPrefillNote')), findsOneWidget);
      expect(find.text('Compte reconnu'), findsNothing);
    },
  );

  testWidgets('a statement for an archived account says so', (tester) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch());
    final archived = Account(
      id: 'a3',
      name: 'Ancien compte',
      type: AccountType.checking,
      institution: 'Boursorama',
      ofxAccountId: _statement,
      currency: 'EUR',
      openingBalanceMinor: 0,
      balanceMinor: 0,
      archived: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accountList: [_otherBankAccount, archived],
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
      ),
    );
    await tester.pumpAndSettle();
    await _stageFile(tester);

    expect(find.text('Compte archivé : Ancien compte'), findsOneWidget);
    expect(find.byKey(const Key('accountFormPrefillNote')), findsNothing);
    expect(find.text('Créer ce compte'), findsNothing);
    expect(_onPressed(tester, _submit), isNull);
  });

  testWidgets('an OFX file for an unknown account opens the prefilled form', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch());
    final accounts = AccountsApi(
      imports.api,
      accounts: [
        Account(
          id: 'a2',
          name: 'Compte BNP',
          type: AccountType.checking,
          institution: 'BNP Paribas',
          currency: 'EUR',
          openingBalanceMinor: 0,
          balanceMinor: 0,
          archived: false,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accounts: accounts,
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
      ),
    );
    await tester.pumpAndSettle();

    await _stageFile(tester);

    // The form opens on its own, carrying what the statement said.
    expect(find.byKey(const Key('accountFormPrefillNote')), findsOneWidget);
    expect(find.text('Courant ••4567'), findsOneWidget);
    expect(find.text('BOURSORAMA BANQUE'), findsOneWidget);

    // Nothing left to fill in: the statement declared its balance, so the form
    // submits as it opened.
    await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
    await tester.pumpAndSettle();

    expect(accounts.created.single['institution'], 'BOURSORAMA BANQUE');
    expect(accounts.created.single['type'], 'checking');
    expect(accounts.created.single['opening_balance_minor'], 123456);
    // The statement's own id is bound to the account, so the next import from
    // it matches on identity rather than on the bank's name.
    expect(accounts.created.single['ofx_account_id'], _statement);

    // The new account becomes the destination, and the file imports into it.
    expect(
      find.byKey(const Key('importDetectedAccountBanner-$_statement')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.pump();

    expect(imports.importCalls.single.accountId, accounts.accounts.last['id']);
    await _settleTimers(tester);
  });

  testWidgets(
    'a balance with a decimal comma or extra decimals prefills the form',
    (tester) async {
      _useDesktopSurface(tester);
      // OFX 1.x allows a decimal comma; extra decimals round half-up, as the
      // backend reads them.
      for (final (balance, minor) in [
        ('1234,56', 123456),
        ('-87.125', -8713),
      ]) {
        final imports = ImportsApi(FakeApi(), importResult: _batch());
        final accounts = AccountsApi(
          imports.api,
          accounts: [_otherBankAccount],
        );
        await tester.pumpWidget(
          _wrap(
            imports: imports,
            accounts: accounts,
            file: PickedImportFile(
              name: 'releve.ofx',
              bytes: _ofxWithBalance(balance),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await _stageFile(tester);
        await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
        await tester.pumpAndSettle();

        expect(accounts.created.single['opening_balance_minor'], minor);
        await tester.pumpWidget(const SizedBox());
        await _settleTimers(tester);
      }
    },
  );

  testWidgets('an unreadable balance still offers the form, with no figure', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch());
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accounts: AccountsApi(imports.api, accounts: [_otherBankAccount]),
        file: PickedImportFile(
          name: 'releve.ofx',
          bytes: _ofxWithBalance('NaN'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _stageFile(tester);

    // The form opens with the balance left for the user to type.
    expect(find.byKey(const Key('accountFormPrefillNote')), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('accountOpeningBalanceField')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      isEmpty,
    );

    // Cancelled, the statement keeps its line and its offer to create.
    await tester.tap(find.byKey(const Key('accountFormCancelButton')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('importCreateDetectedAccountButton-$_statement')),
      findsOneWidget,
    );
  });

  testWidgets('a card statement proposes a deferred-debit card', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi(), importResult: _batch());
    // The user's one account, at another bank: not the card's, but the only
    // account the card can be paid from.
    final lcl = Account(
      id: 'lcl',
      name: 'Courant',
      type: AccountType.checking,
      institution: 'LCL',
      currency: 'EUR',
      openingBalanceMinor: 0,
      balanceMinor: 0,
      archived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    final accounts = AccountsApi(imports.api, accounts: [lcl]);
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accounts: accounts,
        file: PickedImportFile(name: 'carte.ofx', bytes: _cardOfxBytes),
      ),
    );
    await tester.pumpAndSettle();

    await _stageFile(tester);

    // Named for what it is, not for an answer the user hasn't given yet.
    expect(find.text('Carte ••9876'), findsOneWidget);
    expect(find.byKey(const Key('accountCardDebitField')), findsOneWidget);

    await tester.tap(find.byKey(const Key('accountFormSubmitButton')));
    await tester.pumpAndSettle();

    expect(accounts.created.single['type'], 'deferred_card');
    expect(accounts.created.single['opening_balance_minor'], -45210);
    expect(accounts.created.single['ofx_account_id'], '5555444433339876');
    expect(accounts.created.single['settlement_account_id'], 'lcl');
  });

  testWidgets('renders under en without missing localized keys', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        imports: ImportsApi(FakeApi()),
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Drop an OFX or QFX statement'), findsOneWidget);
    expect(find.text('Browse'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('No imports'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a multi-account file shows and imports one line per statement', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(
      FakeApi(),
      importResults: [
        _batch(id: 'b1', accountId: 'a1', newCount: 2, duplicateCount: 0),
        _batch(id: 'b2', accountId: 'a2', newCount: 1, duplicateCount: 1),
      ],
    );
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accountList: [
          _bound(_account, _statement),
          _bound(_savings, '0007654321'),
        ],
        file: PickedImportFile(name: 'releve.ofx', bytes: _multiOfxBytes),
      ),
    );
    await tester.pumpAndSettle();

    await _stageFile(tester);
    expect(
      find.byKey(const Key('importDetectedAccountBanner-$_statement')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('importDetectedAccountBanner-0007654321')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.pump();
    // The other statement stays staged until it is imported in turn.
    expect(
      find.byKey(const Key('importStatementLine-0007654321')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('importSubmitButton-0007654321')));
    await tester.pump();
    await tester.pump();

    expect(
      imports.importCalls.map((call) => (call.accountId, call.statement)),
      [('a1', _statement), ('a2', '0007654321')],
    );
    expect(
      find.byKey(const Key('importStatementLine-0007654321')),
      findsNothing,
    );
    await _settleTimers(tester);
  });

  testWidgets('« Importer tout » imports every statement in one click', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(
      FakeApi(),
      importResults: [
        _batch(id: 'b1', accountId: 'a1', newCount: 2, duplicateCount: 0),
        _batch(id: 'b2', accountId: 'a2', newCount: 1, duplicateCount: 1),
      ],
    );
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accountList: [
          _bound(_account, _statement),
          _bound(_savings, '0007654321'),
        ],
        file: PickedImportFile(name: 'releve.ofx', bytes: _multiOfxBytes),
      ),
    );
    await tester.pumpAndSettle();
    await _stageFile(tester);

    // « Importer tout » takes the primary; each line keeps its own action.
    final importAll = find.byKey(const Key('importAllButton'));
    expect(importAll, findsOneWidget);
    expect(find.text('Importer tout'), findsOneWidget);
    expect(
      tester.widget<AppButton>(find.byKey(_submit)).variant,
      AppButtonVariant.secondary,
    );

    await tester.tap(importAll);
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      imports.importCalls.map((call) => (call.accountId, call.statement)),
      [('a1', _statement), ('a2', '0007654321')],
    );
    expect(
      find.byKey(const Key('importStatementLine-$_statement')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('importStatementLine-0007654321')),
      findsNothing,
    );
    expect(importAll, findsNothing);
    // One toast for the whole run, with the counts summed.
    expect(
      find.text('3 nouvelles opérations · 1 doublon ignoré'),
      findsOneWidget,
    );
    await _settleTimers(tester);
  });

  testWidgets('« Importer tout » carries on past a statement that fails', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(
      FakeApi(),
      importResults: [
        _batch(id: 'b1', accountId: 'a1'),
        _batch(id: 'b2', accountId: 'a2', newCount: 1, duplicateCount: 1),
      ],
      // The first statement's upload fails; the second still goes.
      failingImports: {0},
    );
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        accountList: [
          _bound(_account, _statement),
          _bound(_savings, '0007654321'),
        ],
        file: PickedImportFile(name: 'releve.ofx', bytes: _multiOfxBytes),
      ),
    );
    await tester.pumpAndSettle();
    await _stageFile(tester);

    await tester.tap(find.byKey(const Key('importAllButton')));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      imports.importCalls.map((call) => (call.accountId, call.statement)),
      [('a1', _statement), ('a2', '0007654321')],
    );
    // The failed statement keeps its line, ready to retry; the other left.
    expect(
      find.byKey(const Key('importStatementLine-$_statement')),
      findsOneWidget,
    );
    expect(_onPressed(tester, _submit), isNotNull);
    expect(
      find.byKey(const Key('importStatementLine-0007654321')),
      findsNothing,
    );
    // The failure stays said even though a later statement imported.
    expect(
      find.descendant(
        of: find.byKey(const Key('importErrorBanner')),
        matching: find.text('Une erreur est survenue. Veuillez réessayer.'),
      ),
      findsOneWidget,
    );
    // The toast counts only what landed.
    expect(
      find.text('1 nouvelle opération · 1 doublon ignoré'),
      findsOneWidget,
    );
    await _settleTimers(tester);
  });

  testWidgets('a file staged while an import runs keeps its line', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final imports = ImportsApi(FakeApi());
    final upload = imports.api.hold('POST', '/imports');
    await tester.pumpWidget(
      _wrap(
        imports: imports,
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
        // The next statement of the same account, picked mid-import.
        picker: _SequencePicker([
          PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
          PickedImportFile(name: 'fevrier.ofx', bytes: _ofxBytes),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    await _stageFile(tester);

    await tester.tap(find.byKey(_submit));
    await tester.pump();
    // The import is in flight: the user picks the next file.
    await tester.tap(find.byKey(const Key('importDropZone')));
    await tester.pump();
    await tester.pump();
    expect(find.text('fevrier.ofx'), findsOneWidget);

    upload.complete(importBatchJson(_batch()));
    await tester.pump();
    await tester.pump();

    // The first file's batch landed and is confirmed...
    expect(imports.importCalls.single.fileName, 'releve.ofx');
    expect(
      find.text('42 nouvelles opérations · 3 doublons ignorés'),
      findsOneWidget,
    );
    // ...without taking the new file's line, though it names the same account.
    expect(
      find.descendant(
        of: find.byKey(const Key('importStatementLine-$_statement')),
        matching: find.text('fevrier.ofx'),
      ),
      findsOneWidget,
    );
    expect(_onPressed(tester, _submit), isNotNull);
    await _settleTimers(tester);
  });

  testWidgets('a card without its rule is flagged with the fix', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final card = Account(
      id: 'c1',
      name: 'Carte Visa',
      type: AccountType.deferredCard,
      institution: 'Boursorama',
      currency: 'EUR',
      settlementAccountId: 'a1',
      openingBalanceMinor: 0,
      balanceMinor: 0,
      archived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    await tester.pumpWidget(
      _wrap(
        imports: ImportsApi(FakeApi(), importResult: _batch()),
        accountList: [_account, card],
        file: PickedImportFile(name: 'releve.ofx', bytes: _ofxBytes),
        settlements: const [
          CardSettlementIssue(
            accountId: 'c1',
            kind: CardSettlementIssueKind.noRule,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await _stageFile(tester);
    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.pump();

    expect(
      find.text(
        'Le prélèvement mensuel de Carte Visa compte comme une dépense, en '
        'plus des achats de la carte : créez sa règle de prélèvement.',
      ),
      findsOneWidget,
    );
    expect(find.text('Créer la règle'), findsOneWidget);
    await _settleTimers(tester);
  });
}

final _savings = Account(
  id: 'a2',
  name: 'Livret',
  type: AccountType.savings,
  institution: 'Boursorama',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// [account], bound to the statement whose `ACCTID` is [ofxAccountId].
Account _bound(Account account, String ofxAccountId) => Account(
  id: account.id,
  name: account.name,
  type: account.type,
  institution: account.institution,
  ofxAccountId: ofxAccountId,
  currency: account.currency,
  openingBalanceMinor: account.openingBalanceMinor,
  balanceMinor: account.balanceMinor,
  archived: account.archived,
  createdAt: account.createdAt,
  updatedAt: account.updatedAt,
);

/// One Boursorama customer's checking and savings statements in a single file.
final _multiOfxBytes = utf8.encode('''
<OFX>
<SIGNONMSGSRSV1><SONRS><FI><ORG>BOURSORAMA BANQUE
</FI></SONRS></SIGNONMSGSRSV1>
<BANKMSGSRSV1>
<STMTTRNRS><STMTRS>
<CURDEF>EUR
<BANKACCTFROM>
<BANKID>40618
<ACCTID>0001234567
<ACCTTYPE>CHECKING
</BANKACCTFROM>
</STMTRS></STMTTRNRS>
<STMTTRNRS><STMTRS>
<CURDEF>EUR
<BANKACCTFROM>
<BANKID>40618
<ACCTID>0007654321
<ACCTTYPE>SAVINGS
</BANKACCTFROM>
</STMTRS></STMTTRNRS>
</BANKMSGSRSV1>
</OFX>
''');
