import '../../../core/widgets/money_field.dart';

/// A charge's typed amount in minor units, or `null` unless it is above
/// zero. The field asks what the subscription costs; the sign is the form's.
int? parseSeriesMagnitude(String text, String locale) {
  final minor = parseMoneyMinor(text, locale);
  return minor != null && minor > 0 ? minor : null;
}
