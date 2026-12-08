import '../../../core/widgets/money_field.dart';

/// An optional amount: `null` when empty, `-1` when unreadable (or zero
/// where [allowZero] is off).
int? parseOptionalAmount(String text, String locale, {bool allowZero = true}) {
  if (text.trim().isEmpty) return null;
  final minor = parseMoneyMinor(text, locale);
  if (minor == null || minor < 0 || (!allowZero && minor == 0)) return -1;
  return minor;
}

/// A movement's signed amount: a negative one is a withdrawal, zero is none.
int? parseMovementAmount(String text, String locale) {
  final minor = parseMoneyMinor(text, locale, allowNegative: true);
  return (minor == null || minor == 0) ? null : minor;
}

/// A free note: `null` when blank.
String? optionalNote(String text) {
  final note = text.trim();
  return note.isEmpty ? null : note;
}

/// What the placement form saves. The two opening amounts are only sent on
/// creation.
typedef PlacementDraft = ({
  String name,
  String institution,
  DateTime openedOn,
  int? initialValueMinor,
  int? initialPaymentsMinor,
});

PlacementDraft? placementDraftFromInputs({
  required String name,
  required String institution,
  required DateTime? openedOn,
  required String value,
  required String payments,
  required String locale,
}) {
  final initialValue = parseOptionalAmount(value, locale);
  final initialPayments = parseOptionalAmount(
    payments,
    locale,
    allowZero: false,
  );
  if (openedOn == null || initialValue == -1 || initialPayments == -1) {
    return null;
  }
  return (
    name: name.trim(),
    institution: institution.trim(),
    openedOn: openedOn,
    initialValueMinor: initialValue,
    initialPaymentsMinor: initialPayments,
  );
}

/// A dated amount with an optional note: a movement or a valuation.
typedef DatedAmountDraft = ({DateTime on, int amountMinor, String? note});

/// A movement's input as a draft, or `null` when it doesn't read.
DatedAmountDraft? movementDraftFromInputs({
  required String amount,
  required DateTime? date,
  required String note,
  required String locale,
}) {
  final minor = parseMovementAmount(amount, locale);
  if (minor == null || date == null) return null;
  return (on: date, amountMinor: minor, note: optionalNote(note));
}

/// A valuation's (or a closing's) input as a draft, or `null` when it
/// doesn't read.
DatedAmountDraft? valuationDraftFromInputs({
  required String value,
  required DateTime? date,
  String note = '',
  required String locale,
}) {
  final minor = parseMoneyMinor(value, locale);
  if (minor == null || date == null) return null;
  return (on: date, amountMinor: minor, note: optionalNote(note));
}
