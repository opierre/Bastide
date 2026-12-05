/// The auth feature's published entry point: the only file of
/// `features/auth/` that code outside it imports (see the architecture
/// skill).
library;

export 'application/auth_controller.dart'
    show authControllerProvider, pendingRecoveryCodeProvider;
export 'application/avatar_picture_controllers.dart' show avatarPictureProvider;
export 'application/profile_controllers.dart'
    show
        textSizePreferenceControllerProvider,
        themePreferenceControllerProvider;
export 'domain/password_rule.dart' show minPasswordLength;
export 'presentation/avatar_picker.dart' show AvatarPicker;
export 'presentation/display_name_modal.dart' show DisplayNameModal;
export 'presentation/email_change_modal.dart' show EmailChangeModal;
export 'presentation/forgot_password_screen.dart' show ForgotPasswordScreen;
export 'presentation/login_screen.dart' show LoginScreen;
export 'presentation/password_change_modal.dart' show PasswordChangeModal;
export 'presentation/recovery_code_modal.dart' show RegenerateRecoveryCodeModal;
export 'presentation/recovery_code_screen.dart' show RecoveryCodeScreen;
export 'presentation/register_screen.dart' show RegisterScreen;
