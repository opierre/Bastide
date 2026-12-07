import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/money_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/placement_inputs.dart';
import '../application/placements_controller.dart';
import '../domain/investment.dart';
import 'placement_labels.dart';

/// Opens « Saisir la valeur », or its edit form with [initial].
Future<void> showValuationModal(
  BuildContext context, {
  required Investment investment,
  InvestmentValuation? initial,
}) {
  return showAppModal<void>(
    context: context,
    builder: (_) => ValuationModal(investment: investment, initial: initial),
  );
}

/// The 440 px value modal (`17-placements.md` §Modals): the placement's
/// name as lead; Valeur · Date (today by default, never ahead) · Note.
/// Editing adds a ghost « Supprimer » on the footer's left.
class ValuationModal extends ConsumerStatefulWidget {
  const ValuationModal({super.key, required this.investment, this.initial});

  final Investment investment;
  final InvestmentValuation? initial;

  @override
  ConsumerState<ValuationModal> createState() => _ValuationModalState();
}

class _ValuationModalState extends ConsumerState<ValuationModal>
    with FormSession<ValuationModal, Never> {
  late final _value = textInput();
  late final _date = textInput();
  late final _note = textInput(widget.initial?.note);
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final locale = Localizations.localeOf(context).toString();
    final initial = widget.initial;
    _date.text = AppFormats.forLocale(
      locale,
    ).numericDate(initial?.valuedOn ?? ref.read(clockProvider)());
    if (initial != null) {
      _value.text = formatMoneyInput(initial.valueMinor, locale);
    }
  }

  String _describe(Object error) =>
      localizePlacementError(AppLocalizations.of(context)!, error);

  Future<void> _submit() {
    final locale = Localizations.localeOf(context).toString();
    final controller = ref.read(placementsControllerProvider.notifier);
    final id = widget.investment.id;
    final initial = widget.initial;
    return submit<DatedAmountDraft, void>(
      draft: () => valuationDraftFromInputs(
        value: _value.text,
        date: _date.text,
        note: _note.text,
        locale: locale,
        today: ref.read(clockProvider)(),
      ),
      save: (draft) => initial == null
          ? controller.addValuation(
              id,
              valuedOn: draft.on,
              valueMinor: draft.amountMinor,
              note: draft.note,
            )
          : controller.updateValuation(
              id,
              initial.id,
              valuedOn: draft.on,
              valueMinor: draft.amountMinor,
              note: draft.note,
            ),
      describe: _describe,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final initial = widget.initial;
    const gap = SizedBox(height: AppSpacing.fieldGap);

    return AppModal(
      key: const Key('valuationModal'),
      title: initial == null
          ? l10n.placementEnterValue
          : l10n.placementValuationEditTitle,
      subtitle: Text(widget.investment.name),
      width: AppSizes.inspector,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      leadingAction: initial == null
          ? null
          : AppButton(
              key: const Key('valuationDelete'),
              label: l10n.placementFormDelete,
              variant: AppButtonVariant.ghost,
              onPressed: busy
                  ? null
                  : () => perform<void>(
                      () => ref
                          .read(placementsControllerProvider.notifier)
                          .deleteValuation(widget.investment.id, initial.id),
                      describe: _describe,
                    ),
            ),
      actions: [
        const AppModalCancel(key: Key('valuationCancel')),
        PrimaryButton(
          key: const Key('valuationSubmit'),
          label: l10n.placementFormSave,
          isLoading: busy,
          onPressed: busy ? null : _submit,
        ),
      ],
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: l10n.placementValuationValue,
              helper: l10n.placementValuationHelp,
              child: MoneyField(
                key: const Key('valuationValue'),
                controller: _value,
                currency: widget.investment.currency,
                autofocus: true,
                validator: (value) =>
                    parseMoneyMinor(value ?? '', locale) == null
                    ? l10n.placementValuationValueInvalid
                    : null,
              ),
            ),
            gap,
            LabeledField(
              label: l10n.placementFieldDate,
              child: DateField(
                key: const Key('valuationDate'),
                controller: _date,
                firstDate: DateTime(1950),
                lastDate: ref.watch(clockProvider)(),
                calendarTooltip: l10n.placementFormDatePick,
                validator: (value) =>
                    parsePastDate(
                          value ?? '',
                          locale,
                          ref.read(clockProvider)(),
                        ) ==
                        null
                    ? l10n.placementFormDateInvalid
                    : null,
              ),
            ),
            gap,
            LabeledField(
              label: l10n.placementFieldNote,
              child: TextFormField(
                key: const Key('valuationNote'),
                controller: _note,
                decoration: InputDecoration(
                  hintText: l10n.placementValuationNoteHint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
