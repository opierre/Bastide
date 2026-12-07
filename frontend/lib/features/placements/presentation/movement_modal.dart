import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/app_select.dart';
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

/// Opens « Versement ou retrait », or its edit form with [initial].
Future<void> showMovementModal(
  BuildContext context, {
  required Investment investment,
  InvestmentMovement? initial,
}) {
  return showAppModal<void>(
    context: context,
    builder: (_) => MovementModal(investment: investment, initial: initial),
  );
}

/// The 440 px movement modal (`17-placements.md` §Modals): Montant (a
/// negative amount is a withdrawal) · Date · Note · Transaction liée, a
/// select of the imported transfers of the opposite amount near that date.
/// The link is for the user's reference and changes no total.
class MovementModal extends ConsumerStatefulWidget {
  const MovementModal({super.key, required this.investment, this.initial});

  final Investment investment;
  final InvestmentMovement? initial;

  @override
  ConsumerState<MovementModal> createState() => _MovementModalState();
}

class _MovementModalState extends ConsumerState<MovementModal>
    with FormSession<MovementModal, Never> {
  late final _amount = textInput();
  late final _date = textInput();
  late final _note = textInput(widget.initial?.note);
  late String? _transactionId = widget.initial?.transactionId;
  bool _filled = false;

  @override
  List<Object?> get editedValues => [_transactionId];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final locale = Localizations.localeOf(context).toString();
    final initial = widget.initial;
    _date.text = AppFormats.forLocale(
      locale,
    ).numericDate(initial?.occurredOn ?? ref.read(clockProvider)());
    if (initial != null) {
      _amount.text = formatMoneyInput(initial.amountMinor, locale);
    }
  }

  /// The lookup the « Transaction liée » select lists, once the amount and
  /// the date both read.
  LinkQuery? _query(String locale) {
    final amount = parseMovementAmount(_amount.text, locale);
    final date = parsePastDate(_date.text, locale, ref.read(clockProvider)());
    if (amount == null || date == null) return null;
    return (
      investmentId: widget.investment.id,
      amountMinor: amount,
      on: date,
      movementId: widget.initial?.id,
    );
  }

  String _describe(Object error) =>
      localizePlacementError(AppLocalizations.of(context)!, error);

  Future<void> _submit(List<LinkCandidate>? candidates) {
    final locale = Localizations.localeOf(context).toString();
    final controller = ref.read(placementsControllerProvider.notifier);
    // A link the new amount or date no longer offers is dropped.
    final link =
        candidates == null ||
            candidates.any((c) => c.transactionId == _transactionId)
        ? _transactionId
        : null;
    final id = widget.investment.id;
    final initial = widget.initial;
    return submit<DatedAmountDraft, void>(
      draft: () => movementDraftFromInputs(
        amount: _amount.text,
        date: _date.text,
        note: _note.text,
        locale: locale,
        today: ref.read(clockProvider)(),
      ),
      save: (draft) => initial == null
          ? controller.addMovement(
              id,
              occurredOn: draft.on,
              amountMinor: draft.amountMinor,
              note: draft.note,
              transactionId: link,
            )
          : controller.updateMovement(
              id,
              initial.id,
              occurredOn: draft.on,
              amountMinor: draft.amountMinor,
              note: draft.note,
              transactionId: link,
            ),
      describe: _describe,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final initial = widget.initial;
    final query = _query(locale);
    final candidates = query == null
        ? null
        : ref.watch(linkCandidatesProvider(query)).value;
    const gap = SizedBox(height: AppSpacing.fieldGap);
    void changed(String _) => setState(() {});

    return AppModal(
      key: const Key('movementModal'),
      title: initial == null
          ? l10n.placementAddMovement
          : l10n.placementMovementEditTitle,
      subtitle: Text(widget.investment.name),
      width: AppSizes.inspector,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: () => _submit(candidates),
      leadingAction: initial == null
          ? null
          : AppButton(
              key: const Key('movementDelete'),
              label: l10n.placementFormDelete,
              variant: AppButtonVariant.ghost,
              onPressed: busy
                  ? null
                  : () => perform<void>(
                      () => ref
                          .read(placementsControllerProvider.notifier)
                          .deleteMovement(widget.investment.id, initial.id),
                      describe: _describe,
                    ),
            ),
      actions: [
        const AppModalCancel(key: Key('movementCancel')),
        PrimaryButton(
          key: const Key('movementSubmit'),
          label: l10n.placementFormSave,
          isLoading: busy,
          onPressed: busy ? null : () => _submit(candidates),
        ),
      ],
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: l10n.placementMovementAmount,
              helper: l10n.placementMovementAmountHelp,
              child: MoneyField(
                key: const Key('movementAmount'),
                controller: _amount,
                currency: widget.investment.currency,
                allowNegative: true,
                autofocus: true,
                onChanged: changed,
                validator: (value) =>
                    parseMovementAmount(value ?? '', locale) == null
                    ? l10n.placementMovementAmountInvalid
                    : null,
              ),
            ),
            gap,
            LabeledField(
              label: l10n.placementFieldDate,
              child: DateField(
                key: const Key('movementDate'),
                controller: _date,
                firstDate: DateTime(1950),
                lastDate: ref.watch(clockProvider)(),
                calendarTooltip: l10n.placementFormDatePick,
                onChanged: (_) => setState(() {}),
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
                key: const Key('movementNote'),
                controller: _note,
                decoration: InputDecoration(
                  hintText: l10n.placementMovementNoteHint,
                ),
              ),
            ),
            gap,
            LabeledField(
              label: l10n.placementMovementLink,
              helper: l10n.placementMovementLinkHelp,
              child: AppSelect<String?>(
                key: const Key('movementLink'),
                value:
                    candidates == null ||
                        candidates.any((c) => c.transactionId == _transactionId)
                    ? _transactionId
                    : null,
                items: [
                  AppSelectItem(
                    value: null,
                    label: l10n.placementMovementLinkNone,
                  ),
                  for (final candidate in candidates ?? const <LinkCandidate>[])
                    // The bank label in Geist Mono, then its date and amount.
                    AppSelectItem(
                      value: candidate.transactionId,
                      label: candidate.description,
                      mono: true,
                      detail: l10n.placementMovementLinkDetail(
                        placementDateLabel(locale, candidate.bookedDate),
                        AppFormats.forLocale(locale).money(
                          candidate.amountMinor,
                          currency: candidate.currency,
                        ),
                      ),
                      subtitle: candidate.accountName,
                    ),
                ],
                onChanged: busy || candidates == null
                    ? null
                    : (id) => edit(() => _transactionId = id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
