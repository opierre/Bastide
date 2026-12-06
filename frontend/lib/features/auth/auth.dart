/// What the auth feature publishes to the other features. Anything not
/// exported here is the feature's own (see `test/architecture_spec.dart`).
library;

export 'application/auth_controller.dart' show authControllerProvider;
export 'application/current_user_provider.dart' show currentUserProvider;
export 'application/profile_controllers.dart'
    show
        textSizePreferenceControllerProvider,
        themePreferenceControllerProvider;
export 'domain/password_rule.dart' show minPasswordLength;
export 'presentation/avatar_picker.dart' show AvatarPicker;
export 'presentation/display_name_modal.dart' show DisplayNameModal;
export 'presentation/email_change_modal.dart' show EmailChangeModal;
export 'presentation/password_change_modal.dart' show PasswordChangeModal;
export 'presentation/recovery_code_modal.dart' show RegenerateRecoveryCodeModal;
