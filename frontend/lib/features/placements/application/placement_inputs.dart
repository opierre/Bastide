import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/money_field.dart';

/// A date the user typed, or `null` when it is unreadable or after [today]:
/// every date of this panel is something that already happened.
DateTime? parsePastDate(String text, String locale, DateTime today) {
  final date = parseDateInput(text, locale);
  if (date == null) return null;
  return date.isAfter(DateTime(today.year, today.month, today.day))
      ? null
      : date;
}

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
  required String openedOn,
  required String value,
  required String payments,
  required String locale,
  required DateTime today,
}) {
  final opened = parsePastDate(openedOn, locale, today);
  final initialValue = parseOptionalAmount(value, locale);
  final initialPayments = parseOptionalAmount(
    payments,
    locale,
    allowZero: false,
  );
  if (opened == null || initialValue == -1 || initialPayments == -1) {
    return null;
  }
  return (
    name: name.trim(),
    institution: institution.trim(),
    openedOn: opened,
    initialValueMinor: initialValue,
    initialPaymentsMinor: initialPayments,
  );
}

/// A dated amount with an optional note: a movement or a valuation.
typedef DatedAmountDraft = ({DateTime on, int amountMinor, String? note});

/// A movement's input as a draft, or `null` when it doesn't read.
DatedAmountDraft? movementDraftFromInputs({
  required String amount,
  required String date,
  required String note,
  required String locale,
  required DateTime today,
}) {
  final minor = parseMovementAmount(amount, locale);
  final on = parsePastDate(date, locale, today);
  if (minor == null || on == null) return null;
  return (on: on, amountMinor: minor, note: optionalNote(note));
}

/// A valuation's (or a closing's) input as a draft, or `null` when it
/// doesn't read.
DatedAmountDraft? valuationDraftFromInputs({
  required String value,
  required String date,
  String note = '',
  required String locale,
  required DateTime today,
}) {
  final minor = parseMoneyMinor(value, locale);
  final on = parsePastDate(date, locale, today);
  if (minor == null || on == null) return null;
  return (on: on, amountMinor: minor, note: optionalNote(note));
}
