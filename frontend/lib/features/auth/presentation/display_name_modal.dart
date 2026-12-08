import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/profile_controllers.dart';
import '../domain/display_name.dart';

/// « Changer de nom d’utilisateur », the 420 px modal opened from the
/// username row of Settings › Profil (`09-settings.md`, Username modal). The
/// display name is also a login name, so the lead says the new one replaces
/// the old for signing in.
///
/// A malformed or taken name is refused under the field; any other failure
/// is the frame's save banner, the input kept.
class DisplayNameModal extends ConsumerStatefulWidget {
  const DisplayNameModal({super.key, required this.initialName});

  final String initialName;

  @override
  ConsumerState<DisplayNameModal> createState() => _DisplayNameModalState();
}

/// The one field a refused name points at.
enum _NameField { name }

class _DisplayNameModalState extends ConsumerState<DisplayNameModal>
    with FormSession<DisplayNameModal, _NameField> {
  late final _nameController = textInput(widget.initialName);

  @override
  void initState() {
    super.initState();
    // The save button and the format error follow the field.
    _nameController.addListener(() => setState(() {}));
  }

  bool get _canSave =>
      isValidDisplayName(_nameController.text) &&
      normalizeDisplayName(_nameController.text) != widget.initialName;

  Future<void> _save() async {
    if (!_canSave) return;
    final l10n = AppLocalizations.of(context)!;
    await perform<void>(
      () => ref
          .read(profileControllerProvider)
          .setDisplayName(normalizeDisplayName(_nameController.text)),
      describe: (error) =>
          _isTaken(error) ? l10n.authDisplayNameTaken : l10n.authErrorGeneric,
      fieldOf: (error) => _isTaken(error) ? _NameField.name : null,
    );
  }

  static bool _isTaken(Object? error) =>
      error is ApiFailure && error.code == 'DISPLAY_NAME_TAKEN';

  /// A malformed name is refused as it is typed; a taken one under the field
  /// once the server has said so.
  String? _fieldError(AppLocalizations l10n) {
    final text = _nameController.text;
    if (text.isNotEmpty && !isValidDisplayName(text)) {
      return l10n.authDisplayNameInvalid;
    }
    return fieldError(_NameField.name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final nameError = _fieldError(l10n);

    return AppModal(
      key: const Key('displayNameModal'),
      title: l10n.settingsProfileNameModalTitle,
      subtitle: Text(l10n.settingsProfileNameModalLead),
      width: AppModalSizes.w420,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _save,
      actions: [
        const AppModalCancel(key: Key('displayNameModalCancel')),
        PrimaryButton(
          key: const Key('displayNameModalSave'),
          label: l10n.settingsProfileNameModalSave,
          isLoading: busy,
          onPressed: _canSave ? _save : null,
        ),
      ],
      child: LabeledField(
        label: l10n.authDisplayNameLabel,
        helper: l10n.authDisplayNameHelper,
        errorText: nameError,
        child: TextFormField(
          key: const Key('displayNameModalField'),
          controller: _nameController,
          autofillHints: const [AutofillHints.newUsername],
          decoration: nameError != null ? errorFieldDecoration(context) : null,
        ),
      ),
    );
  }
}
