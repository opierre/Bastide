/// Dates as the API writes them: ISO `yyyy-MM-dd` for a day, `yyyy-MM` for a
/// month. Wire formats, never shown to the user (that is `core/l10n/`'s job),
/// so they ignore the locale.
library;

/// `2026-05-12`: a date-only field or query parameter.
String formatWireDate(DateTime date) =>
    '${_pad(date.year, 4)}-${_pad(date.month, 2)}-${_pad(date.day, 2)}';

/// `2026-05`: a month field or query parameter.
String formatWireMonth(DateTime month) =>
    '${_pad(month.year, 4)}-${_pad(month.month, 2)}';

/// A wire date or timestamp, in the local time zone unless it carries one.
DateTime parseWireDate(String value) => DateTime.parse(value);

/// [parseWireDate] for a nullable field.
DateTime? parseOptionalWireDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

/// `2026-05` → the first of that month. `DateTime.parse` needs a day, and the
/// wire deliberately carries none: these are months, not dates.
DateTime parseWireMonth(String value) => DateTime.parse('$value-01');

String _pad(int value, int width) => value.toString().padLeft(width, '0');
