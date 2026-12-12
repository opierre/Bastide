import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'date_display.dart';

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

/// The one place money, counts, percentages and dates are turned into display
/// text, for one locale:
/// `AppFormats.of(context).money(minor, currency: 'EUR')`.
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
  late final _count = NumberFormat.decimalPattern(locale);
  late final _numericDate = DateFormat.yMd(locale);
  late final _longDate = DayMonthFormat.yMMMMd(locale);
  late final _tableDate = DayMonthFormat.yMMMd(locale);
  late final _shortDate = DayMonthFormat.MMMd(locale);

  NumberFormat _moneyFormat(String currency) => _money.putIfAbsent(
    currency,
    // `simpleCurrency` rather than `currency`: the latter prints the ISO code
    // where the glyph belongs (« EUR 2 850,00 »), and every amount in the spec
    // reads with the symbol. A code with no distinct glyph still falls back to
    // the code itself, which is what we want.
    () => NumberFormat.simpleCurrency(locale: locale, name: currency),
  );

  /// « 2 850,00 € », « €2,850.00 », « −42,10 € ». [signed] prefixes a
  /// positive amount with `+`: on for a movement, where the explicit sign
  /// keeps income and expense apart without relying on colour; off for a
  /// balance or a total.
  String money(int minor, {required String currency, bool signed = false}) {
    // Integers only, so it stays exact past 2^53: `intl` formats the whole
    // units and its « ,00 » is swapped for the cents.
    final format = _moneyFormat(currency);
    final separator = format.symbols.DECIMAL_SEP;
    final cents = (minor.abs() % 100).toString().padLeft(2, '0');
    final magnitude = format
        .format(minor.abs() ~/ 100)
        .replaceFirst('${separator}00', '$separator$cents');
    return switch (minor) {
      < 0 => '$minusSign$magnitude',
      > 0 when signed => '+$magnitude',
      _ => magnitude,
    };
  }

  /// « 2 850 € »: [money] rounded to the unit, half away from zero, where a
  /// narrow row has no room for the cents.
  String wholeMoney(int minor, {required String currency}) {
    final format = _moneyFormat(currency);
    final units = (minor.abs() + 50) ~/ 100;
    final magnitude = format
        .format(units)
        .replaceFirst('${format.symbols.DECIMAL_SEP}00', '');
    return minor < 0 && units > 0 ? '$minusSign$magnitude' : magnitude;
  }

  /// « € »: the currency's glyph, or its code where `intl` has none.
  String currencySymbol(String currency) =>
      _moneyFormat(currency).currencySymbol;

  /// « 320 », « 320,5 »: an amount in thousands of its currency, as a property
  /// price reads in a scenario name. Rounded to the unit, so three decimals at
  /// most, trailing zeros dropped; computed on the integer, never a double.
  String thousands(int minor) {
    final units = (minor.abs() + 50) ~/ 100;
    final fraction = (units % 1000)
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    final whole = _count.format(units ~/ 1000);
    final sign = minor < 0 && units > 0 ? minusSign : '';
    return fraction.isEmpty
        ? '$sign$whole'
        : '$sign$whole$decimalSeparator$fraction';
  }

  /// « 1 234 »: a count of things, grouped the locale's way.
  String count(int value) => _count.format(value);

  /// The locale's decimal separator: « , » in French, « . » in English.
  String get decimalSeparator => _count.symbols.DECIMAL_SEP;

  /// « 12/05/2026 », « 5/12/2026 »: the short numeric date every form reads
  /// and writes, and the lists that print a date as a form would.
  String numericDate(DateTime date) => _numericDate.format(date);

  /// « 12 mai 2026 », « May 12, 2026 »: a date stated in a sentence, a summary
  /// line or a caption.
  String longDate(DateTime date) => _longDate.format(date);

  /// « 12 mai 2026 », « May 12, 2026 » with the abbreviated month: a date in a
  /// table cell or a secondary line.
  String tableDate(DateTime date) => _tableDate.format(date);

  /// « 12 mai », « May 12 »: a date close enough to today that its year goes
  /// without saying.
  String shortDate(DateTime date) => _shortDate.format(date);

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
    // shortcut: a double, exact below 2^53 minor units (about 90 trillion in
    // the currency); compact ticks round far above a cent, upgrade only if an
    // axis ever needs exact cents.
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
  String monthYearShort(DateTime date) => _shortMonthYear.format(date);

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
