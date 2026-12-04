import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/loan_display.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/inline_banner.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/loan_summary_line.dart';
import '../../../core/widgets/loan_terms_fields.dart';
import '../../../core/widgets/modal_parts.dart';
import '../../../core/widgets/money_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/term_slider.dart';
import '../../../core/widgets/yearly_projection_chart.dart';
import '../../../l10n/app_localizations.dart';
import '../application/loan_inputs.dart';
import '../application/mortgages_controller.dart';
import '../domain/mortgage.dart';
import 'mortgage_labels.dart';

/// Opens the create/edit loan modal. Resolves to the saved loan, or `null` when
/// the user cancelled or deleted it.
Future<MortgageDetail?> showMortgageForm(
  BuildContext context, {
  Mortgage? initial,
}) {
  return showAppModal<MortgageDetail>(
    context: context,
    builder: (_) => MortgageFormModal(initial: initial),
  );
}

/// The « Nouveau crédit » modal (`12-credits.md` « Loan form »), laid out as
/// the Simulateur: the inputs pane on the left, its terms typed with the
/// Simulateur's own fields and term slider, and a reading pane on the right
/// (the summary line and the yearly projection) that follows every
/// keystroke. Reused prefilled for « Modifier le crédit », where the ghost
/// « Supprimer » opens its destructive confirmation.
class MortgageFormModal extends ConsumerStatefulWidget {
  const MortgageFormModal({super.key, this.initial});

  final Mortgage? initial;

  @override
  ConsumerState<MortgageFormModal> createState() => _MortgageFormModalState();
}

class _MortgageFormModalState extends ConsumerState<MortgageFormModal>
    with FormSession<MortgageFormModal, MortgageErrorField> {
  late final _labelController = textInput(widget.initial?.label);
  late final _lenderController = textInput(widget.initial?.lender);
  late final _principalController = textInput();
  late final _rateController = textInput();
  late final _dateController = textInput();
  late final _insuranceController = textInput();
  late final _feesController = textInput();

  late MortgageKind _kind = widget.initial?.kind ?? MortgageKind.mortgage;
  late RepaymentType _repayment =
      widget.initial?.repaymentType ?? RepaymentType.constantPayment;
  late String? _propertyId = widget.initial?.propertyId;
  late int _termMonths =
      widget.initial?.termMonths ?? LoanTermScale.defaultMonths;

  /// Guards the one-time locale-aware fill of the amount, rate and date fields,
  /// which needs the active locale and so cannot run in `initState`.
  bool _filled = false;

  bool get _isEditing => widget.initial != null;

  @override
  List<Object?> get editedValues => [
    _kind,
    _repayment,
    _propertyId,
    _termMonths,
  ];

  List<TextEditingController> get _computeInputs => [
    _principalController,
    _rateController,
    _insuranceController,
    _feesController,
  ];

  @override
  void initState() {
    super.initState();
    // Listening starts after the first frame: the prefill writes these
    // controllers during the build, where the preview provider can't be moved.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final controller in _computeInputs) {
        controller.addListener(_requestPreview);
      }
      _requestPreview();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final initial = widget.initial;
    if (initial == null) return;
    final locale = Localizations.localeOf(context).toString();
    _principalController.text = formatMoneyInput(
      initial.principalMinor,
      locale,
    );
    _rateController.text = formatRateInput(initial.annualRateBps, locale);
    _dateController.text = appDateFormat(
      locale,
    ).format(initial.firstPaymentDate);
    if (initial.insuranceMonthlyMinor > 0) {
      _insuranceController.text = formatMoneyInput(
        initial.insuranceMonthlyMinor,
        locale,
      );
    }
    if (initial.upfrontFeesMinor > 0) {
      _feesController.text = formatMoneyInput(initial.upfrontFeesMinor, locale);
    }
  }

  String get _locale => Localizations.localeOf(context).toString();

  LoanInputs get _inputs => LoanInputs(
    locale: _locale,
    label: _labelController.text,
    lender: _lenderController.text,
    kind: _kind,
    repaymentType: _repayment,
    principal: _principalController.text,
    rate: _rateController.text,
    insurance: _insuranceController.text,
    fees: _feesController.text,
    firstPayment: _dateController.text,
    termMonths: _termMonths,
    propertyId: _propertyId,
  );

  /// Asks for a fresh reading once the inputs describe a loan the simulator
  /// can run; otherwise the reading pane says why there is none rather than
  /// showing a figure that would be wrong.
  void _requestPreview() {
    if (!mounted) return;
    final preview = ref.read(loanInstalmentPreviewProvider.notifier);
    final terms = _inputs.previewTerms;
    if (terms == null) {
      preview.clear();
      return;
    }
    preview.request(
      principalMinor: terms.principalMinor,
      annualRateBps: terms.annualRateBps,
      insuranceMonthlyMinor: terms.insuranceMonthlyMinor,
      termMonths: terms.termMonths,
      upfrontFeesMinor: terms.upfrontFeesMinor,
    );
  }

  /// A refusal the save or the preview can pin on one field.
  static MortgageErrorField? _fieldOf(Object? error) =>
      switch (mortgageErrorField(error)) {
        MortgageErrorField.none => null,
        final field => field,
      };

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(mortgagesControllerProvider.notifier);
    return submit<LoanDraft, MortgageDetail>(
      draft: () => _inputs.toDraft(),
      save: (draft) => _isEditing
          ? controller.updateLoan(widget.initial!.id, draft)
          : controller.create(draft),
      // A refused number is explained under that number: the user has to
      // change it, and it is on screen.
      describe: (error) => localizeMortgageError(l10n, error),
      fieldOf: _fieldOf,
    );
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await confirmDestructive(
      title: l10n.mortgageDeleteTitle(widget.initial!.label),
      // What leaves (the Synthèse deduction, the schedule) and what stays
      // (the accounts), as the lead; a confirmation has no body.
      lead: Text(l10n.mortgageDeleteBody, key: const Key('mortgageDeleteBody')),
      confirmLabel: l10n.mortgageDeleteConfirm,
      confirmKey: const Key('mortgageDeleteConfirm'),
    );
    if (!confirmed) return;
    await perform<void>(
      () => ref
          .read(mortgagesControllerProvider.notifier)
          .archive(widget.initial!.id),
      describe: (error) => localizeMortgageError(l10n, error),
      onDone: (_) {
        ref.read(selectedMortgageProvider.notifier).close();
        Navigator.of(context).pop();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currency =
        ref.watch(mortgagesControllerProvider).value?.summary.currency ??
        widget.initial?.currency ??
        '';
    final properties =
        ref.watch(loanPropertiesProvider).value ?? const <LoanProperty>[];
    final preview = ref.watch(loanInstalmentPreviewProvider);
    final interestOnly = _repayment == RepaymentType.interestOnly;
    const rowGap = SizedBox(height: AppSpacing.fieldGap);

    // A refused preview is explained where the save's refusal would be: under
    // the rate or the fees when one of them is the cause, otherwise above the
    // reading (the Simulateur's arrangement).
    final previewError = interestOnly ? null : preview?.error;
    final previewField = mortgageErrorField(previewError);
    final previewMessage = previewError == null
        ? null
        : localizeMortgageError(l10n, previewError);

    final inputs = Column(
      key: const Key('mortgageFormInputs'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LabeledField(
          label: l10n.mortgageFormLabel,
          child: TextFormField(
            key: const Key('mortgageFormLabel'),
            controller: _labelController,
            validator: (value) => (value == null || value.trim().isEmpty)
                ? l10n.mortgageFormLabelRequired
                : null,
          ),
        ),
        rowGap,
        ModalFieldRow(
          start: ModalFieldCell(
            label: l10n.mortgageFormLender,
            input: TextFormField(
              key: const Key('mortgageFormLender'),
              controller: _lenderController,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? l10n.mortgageFormLenderRequired
                  : null,
            ),
          ),
          end: ModalFieldCell(
            label: l10n.mortgageFormFirstPayment,
            input: DateField(
              key: const Key('mortgageFormFirstPayment'),
              controller: _dateController,
              firstDate: DateTime(1970),
              lastDate: DateTime(2100),
              calendarTooltip: l10n.mortgageFormCalendar,
              validator: (value) => parseDateInput(value ?? '', _locale) == null
                  ? l10n.mortgageFormDateInvalid
                  : null,
            ),
          ),
        ),
        rowGap,
        // The two selects take the full width: their French values (« Crédit
        // à la consommation », « Échéance constante ») would not fit a column
        // of the Simulateur's pane.
        LabeledField(
          label: l10n.mortgageFormKind,
          child: AppSelect<MortgageKind>(
            key: const Key('mortgageFormKind'),
            value: _kind,
            // The product label only — it never touches the repayment type.
            onChanged: (value) {
              edit(() => _kind = value);
            },
            items: [
              for (final kind in MortgageKind.values)
                AppSelectItem(
                  value: kind,
                  label: mortgageKindLabel(l10n, kind),
                ),
            ],
          ),
        ),
        rowGap,
        LabeledField(
          label: l10n.mortgageFormRepayment,
          child: AppSelect<RepaymentType>(
            key: const Key('mortgageFormRepayment'),
            value: _repayment,
            onChanged: (value) {
              edit(() => _repayment = value);
              _requestPreview();
            },
            items: [
              for (final type in RepaymentType.values)
                AppSelectItem(
                  value: type,
                  label: repaymentTypeLabel(l10n, type),
                ),
            ],
          ),
        ),
        rowGap,
        // The terms, typed exactly as in the Simulateur.
        LoanTermsFields(
          currency: currency,
          gutter: AppModalSizes.columnGutter,
          rowGap: AppSpacing.fieldGap,
          fees: LoanTermsInput(
            key: const Key('mortgageFormFees'),
            controller: _feesController,
            label: l10n.mortgageFormFees,
            errorText:
                fieldError(MortgageErrorField.fees) ??
                (previewField == MortgageErrorField.fees
                    ? previewMessage
                    : null),
            validator: (value) =>
                parseOptionalMoney(value ?? '', _locale) == null
                ? l10n.mortgageFormAmountOptionalInvalid
                : null,
          ),
          principal: LoanTermsInput(
            key: const Key('mortgageFormPrincipal'),
            controller: _principalController,
            label: l10n.mortgageFormPrincipal,
            validator: (value) {
              final amount = parseMoneyMinor(value ?? '', _locale);
              return amount == null || amount <= 0
                  ? l10n.mortgageFormAmountInvalid
                  : null;
            },
          ),
          rate: LoanTermsInput(
            key: const Key('mortgageFormRate'),
            controller: _rateController,
            label: l10n.mortgageFormRate,
            errorText:
                fieldError(MortgageErrorField.rate) ??
                (previewField == MortgageErrorField.rate
                    ? previewMessage
                    : null),
            validator: (value) => parseRateBps(value ?? '') == null
                ? l10n.mortgageFormRateInvalid
                : null,
          ),
          insurance: LoanTermsInput(
            key: const Key('mortgageFormInsurance'),
            controller: _insuranceController,
            label: l10n.mortgageFormInsurance,
            validator: (value) =>
                parseOptionalMoney(value ?? '', _locale) == null
                ? l10n.mortgageFormAmountOptionalInvalid
                : null,
          ),
          term: TermSlider(
            termMonths: _termMonths,
            minMonths: LoanTermScale.minMonths,
            maxMonths: LoanTermScale.maxMonths,
            stepMonths: LoanTermScale.stepMonths,
            sliderKey: const Key('mortgageFormTerm'),
            valueKey: const Key('mortgageFormTermValue'),
            onChanged: (months) {
              edit(() => _termMonths = months);
              _requestPreview();
            },
          ),
        ),
        // Without a property to link there is nothing to pick: the field
        // stays away rather than offering « Aucun » alone.
        if (properties.isNotEmpty || _propertyId != null) ...[
          rowGap,
          LabeledField(
            label: l10n.mortgageFormProperty,
            errorText: fieldError(MortgageErrorField.property),
            child: AppSelect<String?>(
              key: const Key('mortgageFormProperty'),
              value: _propertyId,
              onChanged: (value) {
                edit(() => _propertyId = value);
              },
              items: [
                // An existing link cannot be cleared through the API (null
                // means "absent" on a patch), so « Aucun » is only offered
                // while nothing is linked.
                if (widget.initial?.propertyId == null)
                  AppSelectItem<String?>(
                    value: null,
                    label: l10n.mortgageFormPropertyNone,
                  ),
                for (final property in properties)
                  AppSelectItem<String?>(
                    value: property.id,
                    label: property.label,
                    subtitle: property.address,
                  ),
              ],
            ),
          ),
        ],
      ],
    );

    final computed = interestOnly ? null : preview?.value;
    final reading = Column(
      key: const Key('mortgageFormReading'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (previewMessage != null &&
            previewField == MortgageErrorField.none) ...[
          InlineBanner(
            key: const Key('mortgageFormPreviewError'),
            message: previewMessage,
          ),
          const SizedBox(height: AppSimulator.readingGap),
        ],
        LoanSummaryLine(
          key: const Key('mortgageFormSummary'),
          captionMaxLines: 3,
          currency: computed?.currency ?? currency,
          emptyCaption: interestOnly
              ? l10n.mortgageFormInterestOnly
              : l10n.mortgageFormInstalmentEmpty,
          figures: computed == null
              ? null
              : (
                  totalInstalmentMinor: computed.totalInstalmentMinor,
                  monthlyPaymentMinor: computed.monthlyPaymentMinor,
                  insuranceMonthlyMinor: computed.insuranceMonthlyMinor,
                  termMonths: computed.termMonths,
                  totalCostMinor: computed.totalCostMinor,
                  totalInterestMinor: computed.totalInterestMinor,
                  totalInsuranceMinor: computed.totalInsuranceMinor,
                  upfrontFeesMinor: computed.upfrontFeesMinor,
                  taegBps: computed.taegBps,
                ),
        ),
        const SizedBox(height: AppSimulator.readingGap / 2),
        Divider(height: 1, thickness: 1, color: context.colors.line),
        const SizedBox(height: AppSimulator.readingGap / 2),
        SizedBox(
          height: AppLoans.formChartHeight,
          child: YearlyProjection(
            currency: computed?.currency ?? currency,
            emptyText: interestOnly
                ? l10n.mortgageFormChartInterestOnly
                : l10n.mortgageFormChartEmpty,
            years: computed == null
                ? null
                : [
                    for (final row in computed.yearly)
                      (
                        year: row.year,
                        capitalMinor: row.principalMinor,
                        interestMinor: row.interestMinor,
                      ),
                  ],
          ),
        ),
      ],
    );

    return AppModal(
      title: _isEditing
          ? l10n.mortgageFormEditTitle
          : l10n.mortgageFormCreateTitle,
      width: AppModalSizes.w960,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      leadingAction: _isEditing
          ? AppButton(
              key: const Key('mortgageFormDelete'),
              label: l10n.mortgageFormDelete,
              variant: AppButtonVariant.ghost,
              onPressed: _delete,
            )
          : null,
      actions: [
        const AppModalCancel(key: Key('mortgageFormCancel')),
        PrimaryButton(
          key: const Key('mortgageFormSubmit'),
          label: l10n.mortgageFormSave,
          isLoading: busy,
          onPressed: _submit,
        ),
      ],
      child: Form(
        key: formKey,
        // The Simulateur's two panes inside the modal body: the hairline runs
        // the full height of the taller one.
        child: Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: AppLoans.formInputsWidth, child: inputs),
                const SizedBox(
                  width: AppLoans.formInputsGap + 1 + AppLoans.formReadingGap,
                ),
                Expanded(child: reading),
              ],
            ),
            PositionedDirectional(
              top: 0,
              bottom: 0,
              start: AppLoans.formInputsWidth + AppLoans.formInputsGap,
              child: SizedBox(
                width: 1,
                child: ColoredBox(color: context.colors.line),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
