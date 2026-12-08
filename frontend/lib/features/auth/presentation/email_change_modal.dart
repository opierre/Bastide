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
import '../domain/email_address.dart';
import 'auth_error_localizer.dart';
import 'password_field.dart';

/// « Changer d’adresse e-mail », the 420 px modal opened from the email row
/// of Settings › Profil (`09-settings.md`, Email modal). The email is also a
/// login identifier, so the current password is asked first, as for the
/// recovery code: an unattended open session can't move the login elsewhere.
///
/// A malformed or taken address is refused under its field, a wrong password
/// under the password; any other failure is the frame's save banner, the
/// input kept.
class EmailChangeModal extends ConsumerStatefulWidget {
  const EmailChangeModal({super.key, required this.initialEmail});

  final String initialEmail;

  @override
  ConsumerState<EmailChangeModal> createState() => _EmailChangeModalState();
}

/// The fields a refused email change can point at.
enum _EmailField { email, password }

class _EmailChangeModalState extends ConsumerState<EmailChangeModal>
    with FormSession<EmailChangeModal, _EmailField> {
  late final _emailController = textInput(widget.initialEmail);
  late final _passwordController = textInput();

  String get _email => _emailController.text.trim();

  bool get _canSave =>
      isValidEmail(_email) &&
      _email != widget.initialEmail &&
      _passwordController.text.isNotEmpty;

  Future<void> _save() async {
    if (!_canSave) return;
    final l10n = AppLocalizations.of(context)!;
    await perform<void>(
      () => ref
          .read(profileControllerProvider)
          .changeEmail(
            email: _email,
            currentPassword: _passwordController.text,
          ),
      describe: (error) => switch (_codeOf(error)) {
        'EMAIL_TAKEN' => l10n.settingsEmailTaken,
        'EMAIL_INVALID' => l10n.authEmailInvalid,
        'INVALID_CREDENTIALS' => l10n.settingsPasswordWrongPassword,
        _ => localizeAuthError(l10n, error),
      },
      fieldOf: (error) => switch (_codeOf(error)) {
        'EMAIL_TAKEN' || 'EMAIL_INVALID' => _EmailField.email,
        'INVALID_CREDENTIALS' => _EmailField.password,
        _ => null,
      },
    );
  }

  static String? _codeOf(Object? error) =>
      error is ApiFailure ? error.code : null;

  /// A malformed address is refused as it is typed; a refused one under the
  /// field once the server has said so.
  String? _emailError(AppLocalizations l10n) {
    if (_email.isNotEmpty && !isValidEmail(_email)) {
      return l10n.authEmailInvalid;
    }
    return fieldError(_EmailField.email);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final emailError = _emailError(l10n);
    final passwordError = fieldError(_EmailField.password);

    void refresh(String _) => setState(() {});

    return AppModal(
      key: const Key('emailChangeModal'),
      title: l10n.settingsEmailModalTitle,
      subtitle: Text(l10n.settingsEmailModalLead),
      width: AppModalSizes.w420,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _save,
      actions: [
        const AppModalCancel(key: Key('emailModalCancel')),
        PrimaryButton(
          key: const Key('emailModalSave'),
          label: l10n.settingsEmailModalSave,
          isLoading: busy,
          onPressed: _canSave ? _save : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: l10n.settingsEmailNewLabel,
            errorText: emailError,
            child: AuthTextField(
              fieldKey: const Key('emailModalField'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              hasError: emailError != null,
              onChanged: refresh,
            ),
          ),
          const SizedBox(height: AppSpacing.fieldGap),
          LabeledField(
            label: l10n.settingsPasswordCurrentLabel,
            errorText: passwordError,
            child: PasswordField(
              fieldKey: const Key('emailModalPasswordField'),
              controller: _passwordController,
              hasError: passwordError != null,
              onChanged: refresh,
            ),
          ),
        ],
      ),
    );
  }
}
