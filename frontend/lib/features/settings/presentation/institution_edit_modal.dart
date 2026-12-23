import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/institutions/institution.dart';
import '../../../core/pictures/pictures.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/institution_avatar.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/logo_url_modal.dart';
import '../../../core/widgets/monogram_avatar.dart';
import '../../../core/widgets/picture_crop_modal.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/institution_edit_controller.dart';
import '../data/institutions_repository.dart';
import 'institutions_section.dart';

/// « Modifier l’établissement » (`09-settings.md` §Établissements), 480 px:
/// the name, written on everything that names the institution, and the logo.
/// Both wait for « Enregistrer ».
///
/// A name that is another institution's is not an error: the form then says
/// the two will be merged and its button becomes « Réunir ».
class InstitutionEditModal extends ConsumerStatefulWidget {
  const InstitutionEditModal({super.key, required this.institution});

  final Institution institution;

  @override
  ConsumerState<InstitutionEditModal> createState() =>
      _InstitutionEditModalState();
}

enum _Field { name, logo }

/// The institution that already has the typed name.
typedef _Existing = ({String typed, String name, bool hasLogo});

class _InstitutionEditModalState extends ConsumerState<InstitutionEditModal>
    with FormSession<InstitutionEditModal, _Field> {
  late final _name = textInput(widget.institution.name);
  LogoChange? _logo;
  _Existing? _existing;

  @override
  List<Object?> get editedValues => [_logo];

  @override
  void initState() {
    super.initState();
    _name.addListener(() {
      if (_existing case final existing? when existing.typed != _name.text) {
        setState(() => _existing = null);
      }
    });
  }

  InstitutionEditController get _controller =>
      ref.read(institutionEditControllerProvider.notifier);

  Future<void> _pick() async {
    final image = await _controller.pick();
    if (image != null && mounted) await _crop(image);
  }

  Future<void> _fromUrl() async {
    final image = await showAppModal<ui.Image>(
      context: context,
      builder: (_) => const LogoUrlModal(),
    );
    if (image != null && mounted) await _crop(image);
  }

  Future<void> _crop(ui.Image image) async {
    Uint8List? png;
    await showAppModal<void>(
      context: context,
      builder: (_) =>
          _LogoCropModal(image: image, onCropped: (cropped) => png = cropped),
    );
    if (png != null && mounted) edit(() => _logo = (png: png));
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final name = _name.text.trim();
    if (name.isEmpty) {
      showFieldError(_Field.name, l10n.institutionNameRequired);
      return;
    }
    final typed = _name.text;
    // `false` when the name turned out to be another institution's: the form
    // stays open to ask about the merge.
    await perform<bool>(
      () async {
        try {
          await _controller.save(
            widget.institution.name,
            name: name,
            merge: _existing != null,
            logo: _logo,
          );
          return true;
        } on ApiFailure catch (failure) {
          final details = failure.details;
          if (failure.code != 'INSTITUTION_EXISTS' || details == null) rethrow;
          _existing = (
            typed: typed,
            name: details['name'] as String,
            hasLogo: details['has_logo'] as bool,
          );
          return false;
        }
      },
      describe: (error) => switch (_logoFailure(error)) {
        final failure? => logoFailureText(l10n, failure),
        null => l10n.institutionSaveError,
      },
      fieldOf: (error) => _logoFailure(error) == null ? null : _Field.logo,
      onDone: (saved) {
        if (saved) Navigator.of(context).pop();
      },
    );
  }

  static PictureUploadFailure? _logoFailure(Object error) => switch (error) {
    ApiFailure(code: 'RULE_LOGO_TOO_LARGE') => PictureUploadFailure.tooLarge,
    ApiFailure(code: 'RULE_LOGO_INVALID_IMAGE') =>
      PictureUploadFailure.invalidType,
    _ => null,
  };

  String _appliesTo(AppLocalizations l10n) => l10n.institutionAppliesTo(
    switch (institutionUsage(l10n, widget.institution)) {
      [final a, final b, final c] => l10n.institutionUsageThree(a, b, c),
      [final a, final b] => l10n.institutionUsageTwo(a, b),
      final usage => usage.join(),
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Watched here, not by the logo field alone: a merge hides that field, and
    // the controller must outlive the save.
    final picture = ref.watch(institutionEditControllerProvider);
    final nameError = fieldError(_Field.name);
    final existing = _existing;

    return AppModal(
      key: const Key('institutionEditModal'),
      title: l10n.institutionEditTitle,
      width: AppModalSizes.w480,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _save,
      actions: [
        const AppModalCancel(key: Key('institutionEditCancel')),
        PrimaryButton(
          key: const Key('institutionEditSave'),
          label: existing == null
              ? l10n.institutionSave
              : l10n.institutionMerge,
          isLoading: busy,
          onPressed: _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: l10n.institutionNameLabel,
            helper: _appliesTo(l10n),
            errorText: nameError,
            child: TextField(
              key: const Key('institutionEditName'),
              controller: _name,
              maxLength: 255,
              decoration:
                  (nameError == null
                          ? const InputDecoration()
                          : errorFieldDecoration(context))
                      .copyWith(counterText: ''),
            ),
          ),
          const SizedBox(height: AppSpacing.fieldGap),
          if (existing == null)
            _logoField(l10n, picture)
          else
            _MergeNotice(source: widget.institution.name, existing: existing),
        ],
      ),
    );
  }

  Widget _logoField(AppLocalizations l10n, InstitutionEditState state) {
    final change = _logo;
    final hasLogo = change == null
        ? widget.institution.logo != null
        : change.png != null;
    final enabled = !state.busy && !busy;
    return LabeledField(
      label: l10n.ruleFormLogoLabel,
      helper: l10n.institutionLogoHelper,
      errorText: switch (state.failure) {
        final failure? => logoFailureText(l10n, failure),
        null => fieldError(_Field.logo),
      },
      child: Row(
        children: [
          InstitutionAvatar(
            key: const Key('institutionEditLogo'),
            name: widget.institution.name,
            size: MonogramAvatar.large,
            logo: change == null ? widget.institution.logo : null,
            picture: change?.png,
          ),
          const SizedBox(width: AppSpacing.sm),
          // Wraps rather than overflows: the French labels run long.
          Flexible(
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                AppButton(
                  key: const Key('institutionLogoChoose'),
                  label: hasLogo
                      ? l10n.ruleFormLogoReplace
                      : l10n.ruleFormLogoChoose,
                  onPressed: enabled ? _pick : null,
                ),
                AppButton(
                  key: const Key('institutionLogoFromUrl'),
                  label: l10n.ruleFormLogoFromUrl,
                  onPressed: enabled ? _fromUrl : null,
                ),
                if (hasLogo)
                  AppButton(
                    key: const Key('institutionLogoRemove'),
                    label: l10n.ruleFormLogoRemove,
                    variant: AppButtonVariant.ghost,
                    onPressed: enabled
                        ? () => edit(() => _logo = (png: null))
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What « Réunir » will do, beside the avatar both will carry.
class _MergeNotice extends StatelessWidget {
  const _MergeNotice({required this.source, required this.existing});

  final String source;
  final _Existing existing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('institutionMergeNotice'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.smPlus,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: colors.lineStrong),
          borderRadius: BorderRadius.circular(AppRadii.container),
        ),
        child: Row(
          children: [
            InstitutionAvatar.institution(
              name: existing.name,
              size: MonogramAvatar.large,
            ),
            const SizedBox(width: AppSpacing.smPlus),
            Expanded(
              child: Text(
                existing.hasLogo
                    ? l10n.institutionMergeWithLogo(existing.name, source)
                    : l10n.institutionMergeNoLogo(existing.name, source),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The square crop step between choosing a picture and seeing it in the form.
class _LogoCropModal extends ConsumerWidget {
  const _LogoCropModal({required this.image, required this.onCropped});

  final ui.Image image;
  final ValueChanged<Uint8List> onCropped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(institutionEditControllerProvider);
    return PictureCropModal(
      image: image,
      title: l10n.ruleLogoCropTitle,
      lead: l10n.ruleLogoCropLead,
      cancelLabel: l10n.modalCancel,
      saveLabel: l10n.ruleLogoCropSave,
      busy: state.busy,
      failureMessage: switch (state.failure) {
        final failure? => logoFailureText(l10n, failure),
        null => null,
      },
      onSave: (image, crop) async {
        final png = await ref
            .read(institutionEditControllerProvider.notifier)
            .crop(image, crop);
        if (png == null) return false;
        onCropped(png);
        return true;
      },
    );
  }
}
