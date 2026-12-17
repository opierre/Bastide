import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../clock/clock_provider.dart';
import '../l10n/formats.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'app_modal.dart';
import 'app_tooltip.dart';
import 'app_icon.dart';

/// The shape the field parses: the one [AppFormats.numericDate] prints.
DateFormat _inputFormat(String locale) => DateFormat.yMd(locale);

/// Material's calendar dialog, opened through [showAppDialog] rather than
/// `showDatePicker`, so it appears and leaves on the motion tokens like every
/// other modal (`00` §13). A click on the scrim closes it, as before.
Future<DateTime?> _showCalendar(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  DatePickerMode initialCalendarMode = DatePickerMode.day,
}) {
  final locale = Localizations.localeOf(context);
  return showAppDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    builder: (context) => Localizations.override(
      context: context,
      locale: locale,
      // The dialog's own arrows and switches (our drawings under Material's
      // font name, see pubspec.yaml) at the 20 px their master is drawn for,
      // not Material's 24, so they stay on the pixel grid.
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style:
              (Theme.of(context).iconButtonTheme.style ?? const ButtonStyle())
                  .copyWith(
                    iconSize: const WidgetStatePropertyAll(AppSizes.icon),
                  ),
        ),
        child: IconTheme.merge(
          data: const IconThemeData(size: AppSizes.icon),
          child: SafeArea(
            child: DatePickerDialog(
              initialDate: initialDate,
              firstDate: firstDate,
              lastDate: lastDate,
              initialCalendarMode: initialCalendarMode,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A date input with a calendar beside it, in [DateTime]s: the form hands it
/// [initial] and hears back through [onChanged], and never sees the text.
///
/// Typed *and* picked, not one or the other: someone entering a series of
/// allocations knows the date and types it faster than any calendar opens,
/// while « the last Friday of June » is a question only a calendar answers.
/// The field's text is the single source of truth either way — the picker
/// writes into it, so the form gets one value however it got there.
///
/// The field validates itself: an unreadable date (or an empty one, unless
/// [optional]) and, when [pastOnly], a day after today read from
/// `clockProvider`. [validator] adds a form's own rule on top.
class DateField extends ConsumerStatefulWidget {
  const DateField({
    super.key,
    this.initial,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.pastOnly = false,
    this.optional = false,
    this.calendarTooltip,
    this.validator,
  });

  /// What the field opens with. A later, different value the field doesn't
  /// already read rewrites it: a form filled once its data has loaded.
  final DateTime? initial;

  /// Called on every edit with the date the field now reads, or `null` while
  /// it reads none its own rules accept.
  final ValueChanged<DateTime?> onChanged;

  /// The range the calendar offers (1900 to 2100 when left out). Bounds the
  /// picker only; a [pastOnly] field also ends its calendar on today.
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// Refuses a day after today: the date of something that already happened.
  final bool pastOnly;

  /// An empty field is no date rather than an error.
  final bool optional;

  /// Names the calendar button for assistive tech.
  final String? calendarTooltip;

  /// A form's own rule, run once the field's rules pass: with the date, or
  /// `null` when an [optional] field is empty.
  final String? Function(DateTime?)? validator;

  @override
  ConsumerState<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends ConsumerState<DateField> {
  final _controller = TextEditingController();
  bool _filled = false;

  String get _locale => Localizations.localeOf(context).toString();

  DateTime get _today => DateUtils.dateOnly(ref.read(clockProvider)());

  DateTime get _firstDate => widget.firstDate ?? DateTime(1900);

  DateTime get _lastDate {
    final last = widget.lastDate ?? DateTime(2100);
    return widget.pastOnly && _today.isBefore(last) ? _today : last;
  }

  /// The date the text reads, or `null` when it reads none the field accepts.
  DateTime? _read(String text) {
    final date = parseDateInput(text, _locale);
    if (date == null || (widget.pastOnly && date.isAfter(_today))) return null;
    return date;
  }

  void _write(DateTime? date) => _controller.text = date == null
      ? ''
      : AppFormats.forLocale(_locale).numericDate(date);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    _write(widget.initial);
  }

  @override
  void didUpdateWidget(DateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final initial = widget.initial;
    if (initial != oldWidget.initial && initial != _read(_controller.text)) {
      _write(initial);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validate(String? raw) {
    final l10n = AppLocalizations.of(context)!;
    final text = (raw ?? '').trim();
    if (text.isEmpty) {
      return widget.optional
          ? widget.validator?.call(null)
          : l10n.dateFieldInvalid;
    }
    final date = parseDateInput(text, _locale);
    if (date == null) return l10n.dateFieldInvalid;
    if (widget.pastOnly && date.isAfter(_today)) return l10n.dateFieldFuture;
    return widget.validator?.call(date);
  }

  Future<void> _pick() async {
    final picked = await _showCalendar(
      context,
      // Opens on the date already in the field when there is one, so a calendar
      // reached for after typing lands where the user was rather than back on
      // today.
      initialDate: _clamp(parseDateInput(_controller.text, _locale) ?? _today),
      firstDate: _firstDate,
      lastDate: _lastDate,
    );
    if (picked == null || !mounted) return;
    _write(picked);
    widget.onChanged(picked);
  }

  DateTime _clamp(DateTime date) {
    if (date.isBefore(_firstDate)) return _firstDate;
    if (date.isAfter(_lastDate)) return _lastDate;
    return date;
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      keyboardType: TextInputType.datetime,
      inputFormatters: [_DateInputFormatter.forLocale(_locale)],
      style: tabularNumberStyle(Theme.of(context).textTheme.bodyMedium!),
      decoration: _calendarDecoration(
        context,
        onPressed: _pick,
        tooltip: widget.calendarTooltip,
      ),
      onChanged: (text) => widget.onChanged(_read(text)),
      validator: _validate,
    );
  }
}

/// The calendar button every date input carries, so a day field and a month
/// field read as one family.
InputDecoration _calendarDecoration(
  BuildContext context, {
  required VoidCallback onPressed,
  String? tooltip,
  String? hintText,
}) {
  return InputDecoration(
    hintText: hintText,
    // The 1 px keeps the hover fill off the field's right border.
    suffixIcon: Padding(
      padding: const EdgeInsetsDirectional.only(end: 1),
      child: AppTooltip(
        message: tooltip,
        child: IconButton(
          onPressed: onPressed,
          iconSize: AppSizes.iconSmall,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          icon: AppIcon(AppIcons.calendar, color: context.colors.textTertiary),
        ),
      ),
    ),
    // The 32 px field height is measured without an icon in it; left at
    // Material's default the button's own hit box would push the field taller
    // than the one beside it.
    suffixIconConstraints: const BoxConstraints(
      minWidth: AppSizes.formField - 2,
      maxHeight: AppSizes.formField - 2,
    ),
  );
}

/// [DateField] for the inputs that only ever mean a month — a goal's
/// deadline, a declared month-end total.
///
/// Typed as « MM/AAAA », the slash put in as the month fills, or picked: the
/// calendar opens on its year view and, whatever day is then picked, only its
/// month is kept. The same spelling in every locale — a month has no day to
/// put first or last.
class MonthField extends ConsumerWidget {
  const MonthField({
    super.key,
    required this.controller,
    required this.firstDate,
    required this.lastDate,
    this.focusNode,
    this.hintText,
    this.calendarTooltip,
    this.validator,
    this.onChanged,
  });

  final TextEditingController controller;

  /// The range the calendar offers, as in [DateField]: the picker only.
  final DateTime firstDate;
  final DateTime lastDate;

  final FocusNode? focusNode;
  final String? hintText;
  final String? calendarTooltip;
  final String? Function(String?)? validator;

  /// Called with the first of the month the calendar wrote into the field: a
  /// programmatic change the form's own `onChanged` doesn't see.
  final ValueChanged<DateTime>? onChanged;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    var initial = parseMonthInput(controller.text) ?? ref.read(clockProvider)();
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;

    final picked = await _showCalendar(
      context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      initialCalendarMode: DatePickerMode.year,
    );
    if (picked == null) return;
    final month = DateTime(picked.year, picked.month);
    controller.text = formatMonthInput(month);
    onChanged?.call(month);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: TextInputType.datetime,
      inputFormatters: [_DateInputFormatter.month()],
      style: tabularNumberStyle(Theme.of(context).textTheme.bodyMedium!),
      decoration: _calendarDecoration(
        context,
        onPressed: () => _pick(context, ref),
        tooltip: calendarTooltip,
        hintText: hintText,
      ),
      validator: validator,
    );
  }
}

/// Reads a [MonthField]'s « 03/2025 » (or « 3/2025 ») as the first day of that
/// month, or `null` when it doesn't read as one.
DateTime? parseMonthInput(String raw) {
  final match = RegExp(r'^\s*(\d{1,2})\s*/\s*(\d{4})\s*$').firstMatch(raw);
  if (match == null) return null;
  final month = int.parse(match.group(1)!);
  if (month < 1 || month > 12) return null;
  return DateTime(int.parse(match.group(2)!), month);
}

/// The inverse, for loading a month back into a [MonthField].
String formatMonthInput(DateTime month) =>
    '${month.month.toString().padLeft(2, '0')}/${month.year}';

/// Keeps the field to the locale's own date spelling: digits, and the
/// separator put in for the user as each section fills.
///
/// A date is one shape, not free text — « 12 mars » or « 2026-03-12 » are only
/// ever a red line under the field later — so the field refuses everything that
/// isn't that shape as it is typed, and types the slashes itself. Whether the
/// completed spelling is a real day is [parseDateInput]'s question, asked on
/// submit.
class _DateInputFormatter extends TextInputFormatter {
  _DateInputFormatter._({
    required this.separator,
    required this.sectionLengths,
  });

  /// Reads the shape out of the locale's own short date pattern — « dd/MM/y »
  /// in French, « M/d/y » in English — so nothing here hard-codes an order or
  /// a slash.
  factory _DateInputFormatter.forLocale(String locale) {
    final pattern = _inputFormat(locale).pattern ?? _fallbackPattern;
    final separator = pattern
        .split('')
        .firstWhere(
          (character) => !_letter.hasMatch(character),
          orElse: () => '/',
        );
    final sections = pattern
        .split(separator)
        // A year takes four digits, a day or a month two.
        .map((section) => section.contains('y') ? 4 : 2)
        .toList();
    return _DateInputFormatter._(
      separator: separator,
      sectionLengths: sections.isEmpty ? const [2, 2, 4] : sections,
    );
  }

  /// A month: two digits, a slash, the year.
  factory _DateInputFormatter.month() =>
      _DateInputFormatter._(separator: '/', sectionLengths: const [2, 4]);

  final String separator;
  final List<int> sectionLengths;

  static const _fallbackPattern = 'dd/MM/y';
  static final _letter = RegExp(r'[A-Za-z]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;

    var text = newValue.text;
    var caret = newValue.selection.end.clamp(0, text.length);

    // Backspacing a separator takes the digit in front of it: the separator was
    // typed by the field, not by the user, and putting it straight back would
    // make the key read as dead.
    if (oldValue.text.length == text.length + 1 &&
        caret > 0 &&
        caret < oldValue.text.length &&
        oldValue.text[caret] == separator) {
      text = text.substring(0, caret - 1) + text.substring(caret);
      caret -= 1;
    }

    final formatted = StringBuffer();
    var caretOffset = 0;
    var section = 0;
    var filled = 0;

    for (var index = 0; index < text.length; index++) {
      if (index == caret) caretOffset = formatted.length;
      final character = text[index];

      if (character == separator) {
        // A separator closes the section being typed — « 5/ » is a month in
        // English. Anywhere else it isn't part of a date.
        final isLast = section == sectionLengths.length - 1;
        if (filled == 0 || isLast) return oldValue;
        formatted.write(separator);
        section++;
        filled = 0;
        continue;
      }

      if (!_isDigit(character)) return oldValue;
      if (filled == sectionLengths[section]) {
        // The section is full: the separator goes in rather than making the
        // user reach for it, and the last section simply stops.
        if (section == sectionLengths.length - 1) return oldValue;
        formatted.write(separator);
        section++;
        filled = 0;
      }
      formatted.write(character);
      filled++;
    }
    if (caret >= text.length) caretOffset = formatted.length;

    final result = formatted.toString();
    return TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(
        offset: caretOffset.clamp(0, result.length),
      ),
    );
  }

  bool _isDigit(String character) {
    final code = character.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }
}

/// Reads a [DateField]'s text, or `null` when it isn't a date in this locale.
///
/// Strict: `DateFormat.parse` would happily read « 32/13/2026 » by rolling it
/// over into the next year, and a form that silently books a date the user did
/// not type is worse than one that says it can't read this.
DateTime? parseDateInput(String raw, String locale) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  try {
    return _inputFormat(locale).parseStrict(text);
  } on FormatException {
    return null;
  }
}
