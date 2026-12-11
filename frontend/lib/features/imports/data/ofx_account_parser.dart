import 'dart:convert';

import '../domain/ofx_account_info.dart';

/// Reads the account block out of an OFX/QFX file, client-side.
///
/// This is a header reader, not a second transaction parser: the backend stays
/// the only thing that turns a statement into transactions. All we want here is
/// the answer to "which account is this statement for", early enough to point
/// the import at the right account — or to offer to create it.
///
/// Deliberately regex-based rather than XML-based, for the same reason as the
/// backend parser (`parsers/ofx.py`): French banks emit OFX 1.x SGML with
/// unclosed leaf tags and Latin-1 bytes, which no XML parser will accept.

final _ofxRootRe = RegExp(r'<OFX[>\s]', caseSensitive: false);
// Aggregates are always closed, even in SGML — only leaf tags may be left open.
final _statementRe = RegExp(
  r'<(?:CC)?STMTRS>(.*?)</(?:CC)?STMTRS>',
  caseSensitive: false,
  dotAll: true,
);
final _acctFromRe = RegExp(
  r'<(BANK|CC)ACCTFROM>(.*?)(?:</\1ACCTFROM>|$)',
  caseSensitive: false,
  dotAll: true,
);
// `AVAILBAL` carries a different figure (funds available, including holds), so
// the tag is matched exactly rather than on a `BAL` suffix — same rule as the
// backend parser, which derives the opening balance from this very value.
final _ledgerBalRe = RegExp(
  r'<LEDGERBAL>(.*?)(?:</LEDGERBAL>|$)',
  caseSensitive: false,
  dotAll: true,
);

/// Pulls a leaf value, stopping at the next tag or end of line so it works
/// whether or not the leaf tag is closed.
String? _tag(String block, String tag) {
  final match = RegExp(
    '<$tag>\\s*([^<\r\n]*)',
    caseSensitive: false,
  ).firstMatch(block);
  if (match == null) return null;
  final value = match.group(1)!.trim();
  return value.isEmpty ? null : value;
}

/// Decodes statement bytes, falling back to Latin-1 the way the backend does —
/// a French export is as likely to be Windows-1252 as UTF-8.
String decodeOfx(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes, allowInvalid: true);
  }
}

// A plain decimal with an optional exponent: what Python's `Decimal` reads,
// minus its non-finite values (`NaN`, `Infinity`), which the backend refuses.
final _amountRe = RegExp(r'^([+-]?)(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$');

/// `BALAMT` in minor units, or `null` when it can't be read as a number.
///
/// Mirrors the backend's `_parse_amount_minor`: a `,` decimal mark is read as
/// `.` (OFX 1.x allows it), and extra decimals round half-up on the integer,
/// away from zero, the way `Decimal` + `ROUND_HALF_UP` do. Done on text, never
/// through a `double`, so the prefilled balance is the cent the first import
/// reconciles against.
int? _parseAmountMinor(String? value) {
  final match = _amountRe.firstMatch(value?.trim().replaceAll(',', '.') ?? '');
  if (match == null) return null;
  final whole = match.group(2)!;
  final fraction = match.group(3) ?? '';
  if (whole.isEmpty && fraction.isEmpty) return null;
  final mantissa = BigInt.parse('$whole$fraction');
  if (mantissa == BigInt.zero) return 0;
  final exponent = int.tryParse(match.group(4) ?? '0');
  if (exponent == null) return null;
  // Minor units = mantissa * 10^shift.
  final shift = 2 - fraction.length + exponent;
  // Past 20 digits no amount fits in an int, and 10^shift would be huge.
  if (shift > 20) return null;
  BigInt minor;
  if (shift >= 0) {
    minor = mantissa * BigInt.from(10).pow(shift);
  } else if (-shift > whole.length + fraction.length) {
    minor = BigInt.zero; // below half a cent
  } else {
    final divisor = BigInt.from(10).pow(-shift);
    minor = mantissa ~/ divisor;
    if (mantissa.remainder(divisor) * BigInt.two >= divisor) {
      minor += BigInt.one;
    }
  }
  if (!minor.isValidInt) return null;
  return match.group(1) == '-' ? -minor.toInt() : minor.toInt();
}

/// An OFX timestamp (`YYYYMMDD` plus an optional time and zone we ignore), or
/// `null` when it isn't one. Only the date half is read, and only as a label:
/// the balance itself is what the import reconciles against.
DateTime? _parseDate(String? value) {
  final digits = value?.trim() ?? '';
  if (digits.length < 8) return null;
  final year = int.tryParse(digits.substring(0, 4));
  final month = int.tryParse(digits.substring(4, 6));
  final day = int.tryParse(digits.substring(6, 8));
  if (year == null || month == null || day == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final parsed = DateTime(year, month, day);
  // DateTime rolls an out-of-range day into the next month rather than
  // rejecting it, so 20260231 would silently become 3 March.
  return parsed.month == month && parsed.day == day ? parsed : null;
}

/// The closing balance the statement declares (`LEDGERBAL`), with the date it
/// holds at (`DTASOF`).
///
/// The one figure in the file saying where the account actually stands, as
/// opposed to how it moved — which is what lets the account form propose a real
/// balance instead of asking for one nobody can look up. Read per statement.
///
/// `DTASOF` is mandatory in the spec but not every exporter emits it, so the
/// date is optional and the balance stands on its own without it — the same
/// tolerance the backend's `parse_ledger_balance` applies.
({int amountMinor, DateTime? asOf})? _parseLedgerBalance(String text) {
  final match = _ledgerBalRe.firstMatch(text);
  if (match == null) return null;
  final block = match.group(1)!;
  final amountMinor = _parseAmountMinor(_tag(block, 'BALAMT'));
  if (amountMinor == null) return null;
  return (amountMinor: amountMinor, asOf: _parseDate(_tag(block, 'DTASOF')));
}

/// Whether [bytes] read as an OFX document at all, whatever accounts it names.
///
/// Tells a file that is simply not a statement (unreadable) apart from a
/// statement that names no account (the user picks the destination).
bool isOfxDocument(List<int> bytes) =>
    _ofxRootRe.firstMatch(decodeOfx(bytes)) != null;

/// The account block of every statement in [bytes], in file order — empty when
/// the file isn't OFX or no statement declares an account number.
///
/// A bank may export all of a customer's accounts into one file, one
/// `STMTRS`/`CCSTMTRS` aggregate each; every statement is read on its own, so
/// one account's balance is never proposed for another. A file without those
/// aggregates is read whole, as a single statement.
List<OfxAccountInfo> parseOfxStatements(List<int> bytes) {
  final text = decodeOfx(bytes);
  if (_ofxRootRe.firstMatch(text) == null) return const [];

  final blocks = [
    for (final match in _statementRe.allMatches(text)) match.group(1)!,
  ];
  // The signon block names the bank once for the whole file.
  final organization = _tag(text, 'ORG');
  final statements = blocks.isEmpty ? [text] : blocks;
  final fileBankId = _soleBankId(statements);
  return [
    for (final block in statements)
      ?_statementInfo(block, organization, fileBankId),
  ];
}

/// The one bank code every `BANKACCTFROM` of the file agrees on, or `null` when
/// there is none or they disagree.
///
/// A `CCACCTFROM` has no `BANKID` in the spec — only the card number — so a
/// card statement names no bank of its own. When the same file carries the
/// customer's bank accounts, the card is theirs too: it borrows their code.
/// Two different codes mean an aggregated export, and no card can be pinned on
/// either of them.
String? _soleBankId(List<String> statements) {
  final codes = {
    for (final statement in statements)
      if (_acctFromRe.firstMatch(statement) case final acctFrom?
          when acctFrom.group(1)!.toUpperCase() == 'BANK')
        ?_tag(acctFrom.group(2)!, 'BANKID'),
  };
  return codes.length == 1 ? codes.single : null;
}

OfxAccountInfo? _statementInfo(
  String statement,
  String? organization,
  String? fileBankId,
) {
  final acctFrom = _acctFromRe.firstMatch(statement);
  if (acctFrom == null) return null;
  final block = acctFrom.group(2)!;
  final accountNumber = _tag(block, 'ACCTID');
  if (accountNumber == null) return null;

  // A credit-card statement has no ACCTTYPE — the block it lives in is the type.
  final isCreditCard = acctFrom.group(1)!.toUpperCase() == 'CC';

  final ledgerBalance = _parseLedgerBalance(statement);

  return OfxAccountInfo(
    accountNumber: accountNumber,
    bankId: _tag(block, 'BANKID') ?? (isCreditCard ? fileBankId : null),
    accountType: isCreditCard ? 'CREDITCARD' : _tag(block, 'ACCTTYPE'),
    organization: organization,
    currency: _tag(statement, 'CURDEF'),
    ledgerBalanceMinor: ledgerBalance?.amountMinor,
    ledgerBalanceAsOf: ledgerBalance?.asOf,
  );
}
