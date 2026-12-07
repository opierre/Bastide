import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/modal_parts.dart';
import '../../../core/widgets/money_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/placement_inputs.dart';
import '../application/placements_controller.dart';
import '../domain/investment.dart';
import 'placement_labels.dart';

Future<void> showClosePlacementModal(
  BuildContext context, {
  required Investment investment,
}) {
  return showAppModal<void>(
    context: context,
    builder: (_) => ClosePlacementModal(investment: investment),
  );
}

/// « Clôturer ce placement ? » (`17-placements.md` §Modals, proposal v6
/// `m-investments`): the closing date and the final amount received, side
/// by side. Nothing is lost, so the primary stays ink. The placement leaves the net worth from that date
/// and stays listed, dimmed; a positive amount is recorded as a withdrawal.
class ClosePlacementModal extends ConsumerStatefulWidget {
  const ClosePlacementModal({super.key, required this.investment});

  final Investment investment;

  @override
  ConsumerState<ClosePlacementModal> createState() =>
      _ClosePlacementModalState();
}

class _ClosePlacementModalState extends ConsumerState<ClosePlacementModal>
    with FormSession<ClosePlacementModal, Never> {
  late final _date = textInput();
  late final _amount = textInput();
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final locale = Localizations.localeOf(context).toString();
    _date.text = AppFormats.forLocale(
      locale,
    ).numericDate(ref.read(clockProvider)());
  }

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    return submit<DatedAmountDraft, void>(
      draft: () => valuationDraftFromInputs(
        value: _amount.text,
        date: _date.text,
        locale: locale,
        today: ref.read(clockProvider)(),
      ),
      save: (draft) => ref
          .read(placementsControllerProvider.notifier)
          .close(
            widget.investment.id,
            closedOn: draft.on,
            finalAmountMinor: draft.amountMinor,
          ),
      describe: (error) => localizePlacementError(l10n, error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    return AppModal(
      key: const Key('closePlacementModal'),
      title: l10n.placementCloseTitle,
      subtitle: Text(l10n.placementCloseLead),
      width: AppSizes.inspector,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      actions: [
        const AppModalCancel(key: Key('closePlacementCancel')),
        PrimaryButton(
          key: const Key('closePlacementSubmit'),
          label: l10n.placementCloseSubmit,
          isLoading: busy,
          onPressed: busy ? null : _submit,
        ),
      ],
      child: Form(
        key: formKey,
        child: ModalFieldRow(
          start: ModalFieldCell(
            label: l10n.placementCloseDate,
            input: DateField(
              key: const Key('closePlacementDate'),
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
          end: ModalFieldCell(
            label: l10n.placementCloseAmount,
            input: MoneyField(
              key: const Key('closePlacementAmount'),
              controller: _amount,
              currency: widget.investment.currency,
              validator: (value) => parseMoneyMinor(value ?? '', locale) == null
                  ? l10n.placementCloseAmountInvalid
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
