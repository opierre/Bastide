import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/money_field.dart';

/// The target in minor units, or `null` when [text] doesn't hold a positive
/// amount. A target is what the user is aiming at, so zero is not one — and
/// the field itself refuses a minus sign.
int? parseGoalTarget(String text, String locale) {
  final minor = parseMoneyMinor(text, locale);
  return (minor != null && minor > 0) ? minor : null;
}

/// Whether the optional deadline holds something usable: an empty one is a
/// valid no-deadline goal, a filled one has to read as a month.
bool goalDeadlineIsValid(String text) =>
    text.trim().isEmpty || parseMonthInput(text) != null;

/// What the goal form saves.
typedef GoalDraft = ({String name, int targetMinor, DateTime? targetDate});

/// The goal form's input as a [GoalDraft], or `null` when it doesn't read.
GoalDraft? goalDraftFromInputs({
  required String name,
  required String target,
  required String deadline,
  required String locale,
}) {
  final targetMinor = parseGoalTarget(target, locale);
  if (targetMinor == null || !goalDeadlineIsValid(deadline)) return null;
  return (
    name: name.trim(),
    targetMinor: targetMinor,
    targetDate: parseMonthInput(deadline),
  );
}

/// The signed amount in minor units, or `null` when [text] doesn't hold a
/// usable one. Zero is refused: an allocation of nothing is a line that says
/// nothing, and the ledger is read as a record of decisions.
int? parseAllocationAmount(String text, String locale) {
  final minor = parseMoneyMinor(text, locale, allowNegative: true);
  return (minor == null || minor == 0) ? null : minor;
}

/// What the allocation modal saves.
typedef AllocationDraft = ({
  int amountMinor,
  DateTime allocatedOn,
  String? note,
});

/// The allocation modal's input as an [AllocationDraft], or `null` when it
/// doesn't read.
AllocationDraft? allocationDraftFromInputs({
  required String amount,
  required String date,
  required String note,
  required String locale,
}) {
  final amountMinor = parseAllocationAmount(amount, locale);
  final allocatedOn = parseDateInput(date, locale);
  if (amountMinor == null || allocatedOn == null) return null;
  final trimmed = note.trim();
  return (
    amountMinor: amountMinor,
    allocatedOn: allocatedOn,
    note: trimmed.isEmpty ? null : trimmed,
  );
}
