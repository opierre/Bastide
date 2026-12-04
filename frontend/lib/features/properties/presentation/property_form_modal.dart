import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/modal_parts.dart';
import '../../../core/widgets/money_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/properties_controller.dart';
import '../application/property_inputs.dart';
import '../domain/property.dart';

/// Opens the create/edit property modal. [currency] is the user's, for the
/// amount fields' unit. Resolves to the saved property, or `null` on cancel.
Future<Property?> showPropertyForm(
  BuildContext context, {
  required String currency,
  Property? initial,
}) {
  return showAppModal<Property>(
    context: context,
    builder: (_) => PropertyFormModal(currency: currency, initial: initial),
  );
}

/// Opens the « Nouvelle estimation » modal for [property].
Future<Property?> showRevalueForm(BuildContext context, Property property) {
  return showAppModal<Property>(
    context: context,
    builder: (_) => PropertyRevalueModal(property: property),
  );
}

/// The inverse, for prefilling the field in the locale's own spelling —
/// « 50 », « 33,33 ».
String formatOwnershipInput(int bps, String locale) {
  final whole = '${bps ~/ 100}';
  if (bps % 100 == 0) return whole;
  final separator = NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP;
  return '$whole$separator${(bps % 100).toString().padLeft(2, '0')}';
}

/// An ownership share printed as the locale's percent — « 50 % », « 33,33 % ».
String formatOwnershipShare(int bps, String locale) {
  final format = NumberFormat.percentPattern(locale)
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = 2;
  return format.format(bps / fullOwnershipBps);
}

/// The ARB label of a property's nature — the backend stores the machine value.
String propertyKindLabel(AppLocalizations l10n, PropertyKind kind) =>
    switch (kind) {
      PropertyKind.primaryResidence => l10n.propertyKindPrimaryResidence,
      PropertyKind.rental => l10n.propertyKindRental,
      PropertyKind.secondary => l10n.propertyKindSecondary,
      PropertyKind.other => l10n.propertyKindOther,
    };

/// Whether a refused write belongs under the valuation date — the one field
/// the server refuses on its own (a date in the future).
bool isValuationDateError(Object? error) =>
    error is ApiFailure && error.code == 'PROPERTY_VALUATION_IN_FUTURE';

/// The fields a refused property write can point at.
enum PropertyErrorField { valuedOn }

PropertyErrorField? _propertyErrorField(Object error) =>
    isValuationDateError(error) ? PropertyErrorField.valuedOn : null;

/// Maps the properties feature's stable error `code`s (see
/// `backend/app/features/properties/service.py`) to a localized message.
String localizePropertyError(AppLocalizations l10n, Object? error) {
  if (error is ApiFailure) {
    switch (error.code) {
      case 'PROPERTY_VALUATION_IN_FUTURE':
        return l10n.propertyErrorValuationInFuture;
      case 'PROPERTY_NOT_FOUND':
        return l10n.propertyErrorNotFound;
      case 'VALIDATION_ERROR':
        return l10n.propertyErrorValidation;
    }
  }
  return l10n.propertyErrorGeneric;
}

/// The 620 px « Nouveau bien » modal (`15-synthese.md` §Modals), reused
/// prefilled for « Modifier le bien ». Two columns, fields 14 px apart, the
/// address full width.
class PropertyFormModal extends ConsumerStatefulWidget {
  const PropertyFormModal({super.key, required this.currency, this.initial});

  final String currency;
  final Property? initial;

  @override
  ConsumerState<PropertyFormModal> createState() => _PropertyFormModalState();
}

class _PropertyFormModalState extends ConsumerState<PropertyFormModal>
    with FormSession<PropertyFormModal, PropertyErrorField> {
  late final _labelController = textInput(widget.initial?.label);
  late final _addressController = textInput(widget.initial?.address);
  late final _valueController = textInput();
  late final _valuedOnController = textInput();
  late final _ownershipController = textInput();
  late final _priceController = textInput();
  late final _acquiredOnController = textInput();

  late PropertyKind _kind =
      widget.initial?.kind ?? PropertyKind.primaryResidence;

  /// Guards the one-time locale-aware fill, which needs the active locale and
  /// so cannot run in `initState`.
  bool _filled = false;

  bool get _isEditing => widget.initial != null;

  String get _locale => Localizations.localeOf(context).toString();

  @override
  List<Object?> get editedValues => [_kind];

  @override
  void initState() {
    super.initState();
    // The live « part : … » label follows the value and the share.
    _valueController.addListener(_onInputChanged);
    _ownershipController.addListener(_onInputChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    _fill();
  }

  void _fill() {
    final initial = widget.initial;
    final locale = _locale;
    if (initial == null) {
      _ownershipController.text = formatOwnershipInput(
        fullOwnershipBps,
        locale,
      );
      return;
    }
    _valueController.text = formatMoneyInput(initial.marketValueMinor, locale);
    _valuedOnController.text = appDateFormat(locale).format(initial.valuedOn);
    _ownershipController.text = formatOwnershipInput(
      initial.ownershipBps,
      locale,
    );
    if (initial.acquisitionPriceMinor case final price?) {
      _priceController.text = formatMoneyInput(price, locale);
    }
    if (initial.acquiredOn case final acquiredOn?) {
      _acquiredOnController.text = appDateFormat(locale).format(acquiredOn);
    }
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  /// The held share of the value being typed, or `null` while either input
  /// doesn't read as one.
  int? get _liveShareMinor {
    final value = parseMoneyMinor(_valueController.text, _locale);
    final ownership = parseOwnershipBps(_ownershipController.text);
    if (value == null || value <= 0 || ownership == null) return null;
    return previewHeldShareMinor(value, ownership);
  }

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(propertiesControllerProvider.notifier);
    return submit<PropertyDraft, Property>(
      draft: () => propertyDraftFromInputs(
        label: _labelController.text,
        address: _addressController.text,
        kind: _kind,
        value: _valueController.text,
        valuedOn: _valuedOnController.text,
        ownership: _ownershipController.text,
        price: _priceController.text,
        acquiredOn: _acquiredOnController.text,
        locale: _locale,
      ),
      save: (draft) => _isEditing
          ? controller.updateProperty(widget.initial!.id, draft)
          : controller.create(draft),
      describe: (error) => localizePropertyError(l10n, error),
      fieldOf: _propertyErrorField,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = _locale;
    final liveShare = _liveShareMinor;
    const rowGap = SizedBox(height: AppSpacing.fieldGap);

    String? optionalDate(String? value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return null;
      return parseDateInput(text, locale) == null
          ? l10n.propertyFormDateInvalid
          : null;
    }

    return AppModal(
      title: _isEditing
          ? l10n.propertyFormEditTitle
          : l10n.propertyFormCreateTitle,
      width: AppModalSizes.w620,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      actions: [
        const AppModalCancel(),
        PrimaryButton(
          key: const Key('propertyFormSubmit'),
          label: l10n.propertyFormSave,
          isLoading: busy,
          onPressed: busy ? null : _submit,
        ),
      ],
      // Libellé and Adresse full width, then three pairs, so the grid leaves
      // no empty cell (mockup `#panel=m-networth`).
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: l10n.propertyFormLabel,
              child: TextFormField(
                key: const Key('propertyFormLabel'),
                controller: _labelController,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? l10n.propertyFormLabelRequired
                    : null,
              ),
            ),
            rowGap,
            // An address runs longer than any other field, and it is what
            // tells two similar biens apart.
            LabeledField(
              label: l10n.propertyFormAddress,
              child: TextFormField(
                key: const Key('propertyFormAddress'),
                controller: _addressController,
                keyboardType: TextInputType.streetAddress,
                inputFormatters: [
                  // The API's limit (`ADDRESS_MAX_LENGTH`), so nothing typed
                  // can be refused on save.
                  LengthLimitingTextInputFormatter(propertyAddressMaxLength),
                ],
              ),
            ),
            rowGap,
            ModalFieldRow(
              start: ModalFieldCell(
                label: l10n.propertyFormKind,
                input: AppSelect<PropertyKind>(
                  key: const Key('propertyFormKind'),
                  value: _kind,
                  onChanged: (value) => edit(() => _kind = value),
                  items: [
                    for (final kind in PropertyKind.values)
                      AppSelectItem(
                        value: kind,
                        label: propertyKindLabel(l10n, kind),
                      ),
                  ],
                ),
              ),
              end: ModalFieldCell(
                label: l10n.propertyFormOwnership,
                // The label carries the held share live, so the user sees
                // what enters the synthèse before saving (`15` §Modals). A
                // reading, not an action: `textTertiary`, never the accent.
                trailing: liveShare == null
                    ? null
                    : Text(
                        l10n.propertyFormOwnershipShare(
                          formatAmount(
                            amountMinor: liveShare,
                            currency: widget.currency,
                            locale: locale,
                          ),
                        ),
                        key: const Key('propertyFormOwnershipShare'),
                        style: tabularNumberStyle(
                          Theme.of(context).textTheme.bodySmall!,
                        ).copyWith(color: context.colors.textTertiary),
                      ),
                input: TextFormField(
                  key: const Key('propertyFormOwnership'),
                  controller: _ownershipController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  textAlign: TextAlign.right,
                  style: tabularNumberStyle(
                    Theme.of(context).textTheme.bodyLarge!,
                  ),
                  decoration: InputDecoration(
                    suffixText: '%',
                    suffixStyle: fieldSuffixStyle(context),
                  ),
                  validator: (value) => parseOwnershipBps(value ?? '') == null
                      ? l10n.propertyFormOwnershipInvalid
                      : null,
                ),
              ),
            ),
            rowGap,
            ModalFieldRow(
              start: ModalFieldCell(
                label: l10n.propertyFormValue,
                input: MoneyField(
                  key: const Key('propertyFormValue'),
                  controller: _valueController,
                  currency: widget.currency,
                  validator: (value) {
                    final amount = parseMoneyMinor(value ?? '', locale);
                    return amount == null || amount <= 0
                        ? l10n.propertyFormAmountInvalid
                        : null;
                  },
                ),
              ),
              end: ModalFieldCell(
                label: l10n.propertyFormValuedOn,
                errorText: fieldError(PropertyErrorField.valuedOn),
                input: DateField(
                  key: const Key('propertyFormValuedOn'),
                  controller: _valuedOnController,
                  firstDate: DateTime(1900),
                  // A valuation is a fact already given, never a forecast.
                  lastDate: DateTime.now(),
                  calendarTooltip: l10n.propertyFormCalendar,
                  validator: (value) =>
                      parseDateInput(value ?? '', locale) == null
                      ? l10n.propertyFormDateInvalid
                      : null,
                ),
              ),
            ),
            rowGap,
            ModalFieldRow(
              start: ModalFieldCell(
                label: l10n.propertyFormAcquisitionPrice,
                input: MoneyField(
                  key: const Key('propertyFormAcquisitionPrice'),
                  controller: _priceController,
                  currency: widget.currency,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return null;
                    return parseMoneyMinor(text, locale) == null
                        ? l10n.propertyFormAmountOptionalInvalid
                        : null;
                  },
                ),
              ),
              end: ModalFieldCell(
                label: l10n.propertyFormAcquiredOn,
                input: DateField(
                  key: const Key('propertyFormAcquiredOn'),
                  controller: _acquiredOnController,
                  firstDate: DateTime(1900),
                  lastDate: DateTime.now(),
                  calendarTooltip: l10n.propertyFormCalendar,
                  validator: optionalDate,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// « Nouvelle estimation »: a new declared value with the date it was given.
///
/// The API keeps one declared value per property, so this replaces the
/// previous one. The 420 px modal of `15-synthese.md` §Modals.
class PropertyRevalueModal extends ConsumerStatefulWidget {
  const PropertyRevalueModal({super.key, required this.property});

  final Property property;

  @override
  ConsumerState<PropertyRevalueModal> createState() =>
      _PropertyRevalueModalState();
}

class _PropertyRevalueModalState extends ConsumerState<PropertyRevalueModal>
    with FormSession<PropertyRevalueModal, PropertyErrorField> {
  late final _valueController = textInput();
  late final _valuedOnController = textInput();

  String get _locale => Localizations.localeOf(context).toString();

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    return submit<RevalueDraft, Property>(
      draft: () => revalueDraftFromInputs(
        value: _valueController.text,
        valuedOn: _valuedOnController.text,
        locale: _locale,
      ),
      save: (draft) => ref
          .read(propertiesControllerProvider.notifier)
          .revalue(
            widget.property.id,
            marketValueMinor: draft.marketValueMinor,
            valuedOn: draft.valuedOn,
          ),
      describe: (error) => localizePropertyError(l10n, error),
      fieldOf: _propertyErrorField,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = _locale;
    final property = widget.property;

    return AppModal(
      title: l10n.propertyRevalueTitle,
      // « Studio : 145 000,00 € estimés le 15 mars 2026. » The date is
      // written out, as in running text (mockup `#panel=m-networth`).
      subtitle: Text(
        l10n.propertyRevalueSubtitle(
          property.label,
          formatAmount(
            amountMinor: property.marketValueMinor,
            currency: property.currency,
            locale: locale,
          ),
          DateFormat.yMMMMd(locale).format(property.valuedOn),
        ),
        key: const Key('propertyRevalueSubtitle'),
      ),
      width: AppModalSizes.w420,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      actions: [
        const AppModalCancel(),
        PrimaryButton(
          key: const Key('propertyRevalueSubmit'),
          label: l10n.propertyFormSave,
          isLoading: busy,
          onPressed: busy ? null : _submit,
        ),
      ],
      child: Form(
        key: formKey,
        child: ModalFieldRow(
          start: ModalFieldCell(
            label: l10n.propertyFormValue,
            input: MoneyField(
              key: const Key('propertyRevalueValue'),
              controller: _valueController,
              currency: property.currency,
              validator: (value) {
                final amount = parseMoneyMinor(value ?? '', locale);
                return amount == null || amount <= 0
                    ? l10n.propertyFormAmountInvalid
                    : null;
              },
            ),
          ),
          end: ModalFieldCell(
            label: l10n.propertyFormValuedOn,
            errorText: fieldError(PropertyErrorField.valuedOn),
            input: DateField(
              key: const Key('propertyRevalueValuedOn'),
              controller: _valuedOnController,
              firstDate: DateTime(1900),
              lastDate: DateTime.now(),
              calendarTooltip: l10n.propertyFormCalendar,
              validator: (value) => parseDateInput(value ?? '', locale) == null
                  ? l10n.propertyFormDateInvalid
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
