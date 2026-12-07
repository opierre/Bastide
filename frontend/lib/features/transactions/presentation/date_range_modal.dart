import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/modal_parts.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';

/// Opens the filter bar's date range modal.
///
/// Resolves to the chosen bounds, or `null` when the user cancelled — a pair of
/// nulls is a cleared range, which is why the result is a record rather than a
/// nullable [DateTimeRange].
Future<(DateTime?, DateTime?)?> showTransactionDateRange(
  BuildContext context, {
  DateTime? from,
  DateTime? to,
}) {
  return showAppModal<(DateTime?, DateTime?)>(
    context: context,
    builder: (_) => DateRangeModal(from: from, to: to),
  );
}

/// The « Période » modal (`proposal_v6` `m-transactions`): 420 px, no
/// lead, « Du » · « Au » side by side, « Annuler » · ink « Appliquer ». A
/// reversed range puts the error under « Au » alone. Two [DateField]s, so
/// the range is typed or picked from the very calendar the goal and
/// allocation forms open.
///
/// Material's own [showDateRangePicker] is a full-screen surface with its own
/// header and typography, none of which the app's theme reaches — a second
/// calendar the user would have to learn. Two fields keep one calendar in the
/// app, and let someone who knows the dates type them without opening it at all.
class DateRangeModal extends ConsumerStatefulWidget {
  const DateRangeModal({super.key, this.from, this.to});

  final DateTime? from;
  final DateTime? to;

  @override
  ConsumerState<DateRangeModal> createState() => _DateRangeModalState();
}

class _DateRangeModalState extends ConsumerState<DateRangeModal>
    with FormSession<DateRangeModal, Never> {
  late final _fromController = textInput();
  late final _toController = textInput();

  /// Guards the one-time fill of both fields: they round-trip through the same
  /// locale-aware formatter that re-reads them on submit, and the locale is
  /// only available once the widget is mounted.
  bool _filled = false;

  /// The calendar's bounds — the same decade back and year forward the filter
  /// has always offered, since a range is asked of history, not of the future.
  late final _now = ref.read(clockProvider)();
  late final _firstDate = DateTime(_now.year - 10);
  late final _lastDate = DateTime(_now.year + 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final locale = Localizations.localeOf(context).toString();
    final format = AppFormats.forLocale(locale);
    if (widget.from case final date?) {
      _fromController.text = format.numericDate(date);
    }
    if (widget.to case final date?) {
      _toController.text = format.numericDate(date);
    }
  }

  /// Validates one bound against the other: a filled field has to be a date the
  /// locale can read, an empty one is only allowed when its partner is empty
  /// too, and the pair has to run forwards.
  String? _validate(String? raw, {required bool isFrom}) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final text = (raw ?? '').trim();
    final otherText = (isFrom ? _toController.text : _fromController.text)
        .trim();

    if (text.isEmpty) {
      return otherText.isEmpty ? null : l10n.transactionsDateRangeIncomplete;
    }

    final date = parseDateInput(text, locale);
    if (date == null) return l10n.transactionsDateRangeInvalid;

    // Only the end field reports the ordering, so a reversed range underlines
    // one date rather than both.
    if (isFrom) return null;
    final start = parseDateInput(otherText, locale);
    if (start != null && date.isBefore(start)) {
      return l10n.transactionsDateRangeOrder;
    }
    return null;
  }

  void _apply() {
    if (!(formKey.currentState?.validate() ?? false)) return;
    final locale = Localizations.localeOf(context).toString();
    Navigator.of(context).pop((
      parseDateInput(_fromController.text, locale),
      parseDateInput(_toController.text, locale),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AppModal(
      key: const Key('transactionsDateRangeModal'),
      title: l10n.transactionsDateRangeTitle,
      width: AppModalSizes.w420,
      dirty: dirty,
      onSubmit: _apply,
      actions: [
        const AppModalCancel(key: Key('transactionsDateRangeCancel')),
        PrimaryButton(
          key: const Key('transactionsDateRangeApply'),
          label: l10n.transactionsDateRangeApply,
          onPressed: _apply,
        ),
      ],
      child: Form(
        key: formKey,
        // « Du » · « Au » aligned by their input: the error under « Au »
        // never pushes « Du » down (`00` §7 « Modal », Body).
        child: ModalFieldRow(
          start: ModalFieldCell(
            label: l10n.transactionsDateRangeFromLabel,
            input: DateField(
              key: const Key('transactionsDateRangeFrom'),
              controller: _fromController,
              firstDate: _firstDate,
              lastDate: _lastDate,
              calendarTooltip: l10n.transactionsDateRangePickFrom,
              validator: (value) => _validate(value, isFrom: true),
            ),
          ),
          end: ModalFieldCell(
            label: l10n.transactionsDateRangeToLabel,
            input: DateField(
              key: const Key('transactionsDateRangeTo'),
              controller: _toController,
              firstDate: _firstDate,
              lastDate: _lastDate,
              calendarTooltip: l10n.transactionsDateRangePickTo,
              validator: (value) => _validate(value, isFrom: false),
            ),
          ),
        ),
      ),
    );
  }
}
