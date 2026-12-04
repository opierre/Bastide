import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// The U+2212 minus sign. `intl` emits an ASCII hyphen-minus, which is narrower
/// than the digits around it and breaks the tabular alignment the spec relies
/// on for stacked figures (`00-design-system.md` §3).
const String minusSign = '−';

/// The sign a signed figure is written with: `+` above zero, [minusSign]
/// below, nothing at zero. For figures whose magnitude is formatted apart
/// (« +1,9 », « −17,9 % »).
String signOf(num value) => switch (value) {
  > 0 => '+',
  < 0 => minusSign,
  _ => '',
};

/// The one place money, percentages and months are turned into display text,
/// for one locale: `AppFormats.of(context).money(minor, currency: 'EUR')`.
///
/// Every figure goes through the same rules: integer minor units divided once
/// here, [minusSign] instead of the hyphen `intl` writes, and French month
/// names capitalised where they stand alone as a label. The `intl` formatters
/// are built once per locale (and per currency) and reused, so a chart does
/// not build one per axis label or per tooltip.
class AppFormats {
  AppFormats._(this.locale);

  /// The formats of the app's current locale.
  factory AppFormats.of(BuildContext context) =>
      AppFormats.forLocale(Localizations.localeOf(context).toString());

  /// The formats of [locale] (`fr`, `en`), for code that holds the locale
  /// rather than a context.
  factory AppFormats.forLocale(String locale) =>
      _byLocale.putIfAbsent(locale, () => AppFormats._(locale));

  static final _byLocale = <String, AppFormats>{};

  final String locale;

  final _money = <String, NumberFormat>{};
  final _compactMoney = <(String, int?), NumberFormat>{};
  final _percent = <(int, int), NumberFormat>{};
  late final _monthYear = DateFormat.yMMMM(locale);
  late final _monthName = DateFormat.MMMM(locale);
  late final _shortMonth = DateFormat('LLL', locale);
  late final _shortMonthYear = DateFormat('MMM yy', locale);

  /// « 2 850,00 € », « €2,850.00 », « −42,10 € ». [signed] prefixes a
  /// positive amount with `+`: on for a movement, where the explicit sign
  /// keeps income and expense apart without relying on colour; off for a
  /// balance or a total.
  String money(int minor, {required String currency, bool signed = false}) {
    // `simpleCurrency` rather than `currency`: the latter prints the ISO code
    // where the glyph belongs (« EUR 2 850,00 »), and every amount in the spec
    // reads with the symbol. A code with no distinct glyph still falls back to
    // the code itself, which is what we want.
    final format = _money.putIfAbsent(
      currency,
      () => NumberFormat.simpleCurrency(locale: locale, name: currency),
    );
    final formatted = _withMinus(format.format(minor / 100));
    return signed && minor > 0 ? '+$formatted' : formatted;
  }

  /// A chart axis figure: « 12 k€ », « −1,5 k€ », « €12K ». [minor] is a
  /// `num` because axis ticks fall between cents. [decimalDigits] fixes the
  /// decimals; left null, `intl` keeps a few significant digits.
  String compactMoney(
    num minor, {
    required String currency,
    int? decimalDigits,
  }) {
    final format = _compactMoney.putIfAbsent(
      (currency, decimalDigits),
      () => NumberFormat.compactSimpleCurrency(
        locale: locale,
        name: currency,
        decimalDigits: decimalDigits,
      ),
    );
    return _withMinus(format.format(minor / 100));
  }

  /// A basis-point figure as the locale's percent: « 30,8 % », « 3.25% ».
  /// [digits] decimals at most, [minDigits] at least (defaults to [digits]).
  String percent(int bps, {int digits = 1, int? minDigits}) =>
      _percentOf(bps / 10000, digits, minDigits ?? digits);

  /// A `0..1` ratio as the locale's percent: « 22,3 % » for `0.223`.
  String ratioPercent(double ratio, {int digits = 0}) =>
      _percentOf(ratio, digits, digits);

  /// « Juin 2028 »: a month set alone as a label or a title. French month
  /// names come out of `intl` lowercased; standing alone, the design draws a
  /// leading capital.
  String monthTitle(DateTime date) => _capitalize(_monthYear.format(date));

  /// « juin 2028 »: a month inside a sentence, in the locale's own case.
  String monthYear(DateTime date) => _monthYear.format(date);

  /// « Juin »: the month's name alone, as a label.
  String monthNameTitle(DateTime date) => _capitalize(_monthName.format(date));

  /// « Janv. »: the abbreviated month as a cell label (the month picker).
  String shortMonthTitle(DateTime date) =>
      _capitalize(_shortMonth.format(date));

  /// « janv. »: the abbreviated month under a chart axis tick, in its
  /// standalone form.
  String monthAxis(DateTime date) => _shortMonth.format(date);

  /// « janv. 24 »: an axis tick on a span past a year, where the month alone
  /// is ambiguous.
  String monthYearAxis(DateTime date) => _shortMonthYear.format(date);

  String _percentOf(double value, int maxDigits, int minDigits) {
    final format = _percent.putIfAbsent(
      (minDigits, maxDigits),
      () => NumberFormat.percentPattern(locale)
        ..minimumFractionDigits = minDigits
        ..maximumFractionDigits = maxDigits,
    );
    return _withMinus(format.format(value));
  }

  static String _withMinus(String formatted) =>
      formatted.replaceAll('-', minusSign);

  static String _capitalize(String value) =>
      value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
}
