import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/category_display.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_link.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/category_label.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/modal_parts.dart';
import '../../../core/widgets/money_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../../categories/categories.dart';
import '../application/series_inputs.dart';
import '../application/subscriptions_controller.dart';
import '../domain/recurring_series.dart';
import 'recurring_error_localizer.dart';
import 'recurring_labels.dart';

/// Opens the edit modal for [series]. Resolves to the saved series, or `null`
/// when the user cancelled.
Future<RecurringSeries?> showSeriesForm(
  BuildContext context, {
  required RecurringSeries series,
}) {
  return showAppModal<RecurringSeries>(
    context: context,
    builder: (_) => SeriesFormModal(initial: series),
  );
}

/// The 480 px « Modifier le paiement récurrent » modal (`docs/design/10`
/// § Edit modal, `proposal_v6` `m-subscriptions`): Nom · Compte (read-only)
/// · Montant and Cadence side by side · Catégorie, then « Annuler » ·
/// « Enregistrer ».
///
/// Edit only. A series is never created from scratch: it starts from its
/// charges, in « Marquer comme récurrent », so detection can keep it up to
/// date. Here the user can set a cadence detection never concludes, such as
/// `Irrégulier`.
class SeriesFormModal extends ConsumerStatefulWidget {
  const SeriesFormModal({super.key, required this.initial});

  final RecurringSeries initial;

  @override
  ConsumerState<SeriesFormModal> createState() => _SeriesFormModalState();
}

class _SeriesFormModalState extends ConsumerState<SeriesFormModal>
    with FormSession<SeriesFormModal, Never> {
  late final _labelController = textInput(widget.initial.label);
  late final _amountController = textInput();

  /// Guards the one-time locale-aware fill of [_amountController]: it needs
  /// the active locale, which is unavailable before the widget is mounted.
  bool _amountFilled = false;

  /// The series as last read: a value handed back to detection comes back
  /// in it, along with its cleared flag.
  late RecurringSeries _series = widget.initial;

  late Cadence _cadence = widget.initial.cadence;
  late String? _categoryId = widget.initial.categoryId;

  @override
  List<Object?> get editedValues => [_cadence, _categoryId];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_amountFilled) return;
    final locale = Localizations.localeOf(context).toString();
    // Shown unsigned: the field asks what the subscription costs, and the sign
    // is this form's own statement that a subscription is an outflow.
    _amountController.text = formatMoneyInput(
      widget.initial.expectedAmountMinor.abs(),
      locale,
    );
    _amountFilled = true;
  }

  /// Hands the amount or the cadence back to detection and shows the value it
  /// writes. The rest of the form keeps what the user typed.
  Future<void> _useDetected({bool amount = false, bool cadence = false}) {
    final l10n = AppLocalizations.of(context)!;
    // Already saved: a form untouched before stays clean, so « Annuler » asks
    // nothing.
    final wasDirty = dirty;
    return perform<RecurringSeries>(
      () => ref
          .read(subscriptionsControllerProvider.notifier)
          .updateSeries(
            _series.id,
            releaseAmount: amount,
            releaseCadence: cadence,
          ),
      describe: (error) => localizeRecurringError(l10n, error),
      onDone: (series) => edit(() {
        _series = series;
        if (amount) {
          _amountController.text = formatMoneyInput(
            series.expectedAmountMinor.abs(),
            _locale,
          );
        }
        if (cadence) _cadence = series.cadence;
        if (!wasDirty) markPristine();
      }),
    );
  }

  String get _locale => Localizations.localeOf(context).toString();

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(subscriptionsControllerProvider.notifier);
    return submit<int, RecurringSeries>(
      draft: () => parseSeriesMagnitude(_amountController.text, _locale),
      // Stored negative: a subscription is an outflow, and the ledger's sign
      // convention is not something a form may opt out of.
      save: (magnitude) => controller.updateSeries(
        widget.initial.id,
        label: _labelController.text.trim(),
        categoryId: _categoryId,
        cadence: _cadence,
        expectedAmountMinor: -magnitude,
      ),
      describe: (error) => localizeRecurringError(l10n, error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accounts = ref.watch(subscriptionAccountsProvider).value ?? const [];
    final categories =
        ref.watch(categoriesControllerProvider).value ?? const [];
    final accountName = accounts
        .where((account) => account.id == widget.initial.accountId)
        .firstOrNull
        ?.displayName;
    const gap = SizedBox(height: AppSpacing.fieldGap);
    // Detection never writes to a declared series, so there is nothing to
    // hand back on one.
    final amountPinned = _series.amountSetByUser && !_series.isManual;
    final cadencePinned = _series.cadenceSetByUser && !_series.isManual;

    return AppModal(
      key: const Key('seriesFormModal'),
      title: l10n.subscriptionFormEditTitle,
      width: AppModalSizes.w480,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      actions: [
        const AppModalCancel(key: Key('seriesFormCancel')),
        PrimaryButton(
          key: const Key('seriesFormSubmit'),
          label: l10n.subscriptionFormSave,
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
              label: l10n.subscriptionFormNameLabel,
              child: TextFormField(
                key: const Key('seriesFormName'),
                controller: _labelController,
                autofocus: true,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? l10n.subscriptionFormNameRequired
                    : null,
              ),
            ),
            gap,
            LabeledField(
              label: l10n.subscriptionFormAccountLabel,
              // The account is fixed once the series exists: the API has no
              // way to move one, and a control that silently does nothing is
              // worse than none.
              child: ReadOnlyField(value: accountName ?? ''),
            ),
            gap,
            ModalFieldRow(
              start: ModalFieldCell(
                label: l10n.subscriptionFormAmountLabel,
                helper: amountPinned ? l10n.subscriptionFormPinned : null,
                helperAction: amountPinned
                    ? AppLink(
                        key: const Key('seriesFormAmountUseDetected'),
                        label: l10n.subscriptionFormUseDetected,
                        onTap: () => _useDetected(amount: true),
                      )
                    : null,
                input: MoneyField(
                  key: const Key('seriesFormAmount'),
                  controller: _amountController,
                  currency: widget.initial.currency,
                  validator: (value) =>
                      parseSeriesMagnitude(value ?? '', _locale) == null
                      ? l10n.subscriptionFormAmountInvalid
                      : null,
                ),
              ),
              end: ModalFieldCell(
                label: l10n.subscriptionFormCadenceLabel,
                helper: cadencePinned ? l10n.subscriptionFormPinned : null,
                helperAction: cadencePinned
                    ? AppLink(
                        key: const Key('seriesFormCadenceUseDetected'),
                        label: l10n.subscriptionFormUseDetected,
                        onTap: () => _useDetected(cadence: true),
                      )
                    : null,
                input: AppSelect<Cadence>(
                  key: const Key('seriesFormCadence'),
                  value: _cadence,
                  onChanged: (value) => edit(() => _cadence = value),
                  items: [
                    for (final cadence in Cadence.values)
                      AppSelectItem(
                        value: cadence,
                        label: cadenceLabel(l10n, cadence),
                      ),
                  ],
                ),
              ),
            ),
            gap,
            LabeledField(
              label: l10n.subscriptionFormCategoryLabel,
              child: AppSelect<String?>(
                key: const Key('seriesFormCategory'),
                value: _categoryId,
                onChanged: (value) => edit(() => _categoryId = value),
                items: [
                  AppSelectItem(
                    value: null,
                    label: l10n.subscriptionFormCategoryNone,
                  ),
                  for (final category in categories)
                    AppSelectItem(
                      value: category.id,
                      label: localizedCategoryName(l10n, category.name),
                      leading: _CategoryDot(category: category),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The category label's 8 px dot (radius 2) in the category hue, before the
/// name in the select (`00` §7).
class _CategoryDot extends StatelessWidget {
  const _CategoryDot({required this.category});

  final AppCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: CategoryLabel.dotSize,
      height: CategoryLabel.dotSize,
      decoration: BoxDecoration(
        color: context.categoryColors.forSlug(
          categorySlugFor(name: category.name, kind: category.kind),
        ),
        borderRadius: BorderRadius.circular(AppRadii.bar),
      ),
    );
  }
}
