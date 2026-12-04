import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/money_field.dart';
import '../domain/property.dart';

/// Reads a typed ownership percent as basis points — « 50 » → 5000,
/// « 33,33 » → 3333.
///
/// The one place ownership changes unit (shares are bps).
/// Done on the digits rather than through a double, so 33,33 can never come
/// out as 3332. Accepts a comma or a point, at most two decimals, and only a
/// share the API accepts: above 0 and at most 100 %.
int? parseOwnershipBps(String raw) {
  final match = RegExp(r'^\s*(\d{1,3})(?:[.,](\d{0,2}))?\s*$').firstMatch(raw);
  if (match == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0');
  final bps = int.parse(match.group(1)!) * 100 + int.parse(fraction);
  return bps < 1 || bps > fullOwnershipBps ? null : bps;
}

/// The property form's input as a [PropertyDraft], or `null` when a field
/// does not read. The address, the price and the acquisition date are
/// optional: blank is absent.
PropertyDraft? propertyDraftFromInputs({
  required String label,
  required String address,
  required PropertyKind kind,
  required String value,
  required String valuedOn,
  required String ownership,
  required String price,
  required String acquiredOn,
  required String locale,
}) {
  final marketValue = parseMoneyMinor(value, locale);
  final valued = parseDateInput(valuedOn, locale);
  final ownershipBps = parseOwnershipBps(ownership);
  final priceText = price.trim();
  final acquiredText = acquiredOn.trim();
  final acquisitionPrice = priceText.isEmpty
      ? null
      : parseMoneyMinor(priceText, locale);
  final acquired = acquiredText.isEmpty
      ? null
      : parseDateInput(acquiredText, locale);
  if (marketValue == null ||
      valued == null ||
      ownershipBps == null ||
      (priceText.isNotEmpty && acquisitionPrice == null) ||
      (acquiredText.isNotEmpty && acquired == null)) {
    return null;
  }
  final addressText = address.trim();
  return PropertyDraft(
    label: label.trim(),
    address: addressText.isEmpty ? null : addressText,
    kind: kind,
    marketValueMinor: marketValue,
    valuedOn: valued,
    ownershipBps: ownershipBps,
    acquisitionPriceMinor: acquisitionPrice,
    acquiredOn: acquired,
  );
}

/// What « Nouvelle estimation » saves.
typedef RevalueDraft = ({int marketValueMinor, DateTime valuedOn});

/// The revalue modal's input as a [RevalueDraft], or `null` when it does
/// not read.
RevalueDraft? revalueDraftFromInputs({
  required String value,
  required String valuedOn,
  required String locale,
}) {
  final marketValue = parseMoneyMinor(value, locale);
  final valued = parseDateInput(valuedOn, locale);
  if (marketValue == null || valued == null) return null;
  return (marketValueMinor: marketValue, valuedOn: valued);
}
