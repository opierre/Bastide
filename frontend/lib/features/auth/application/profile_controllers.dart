import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/text_size_preference.dart';
import '../../../core/theme/theme_preference.dart';
import '../../../core/widgets/avatar_choice.dart';
import '../data/auth_repository.dart';
import '../domain/auth_user.dart';
import 'auth_controller.dart';

/// Owns every write to the current user from Settings: each saves through
/// the repository and replaces the session's user with the answer, so the
/// whole app follows at once. Separate from [AuthController] so a refusal
/// (a taken name, a wrong password) is thrown to the caller that asked, not
/// put on the whole session.
class ProfileController {
  ProfileController(this._ref);

  final Ref _ref;

  Future<void> setDisplayName(String displayName) =>
      _update((repo) => repo.updateProfile(displayName: displayName));

  Future<void> changeEmail({
    required String email,
    required String currentPassword,
  }) => _update(
    (repo) => repo.changeEmail(email: email, currentPassword: currentPassword),
  );

  /// The answer carries no user: nothing on the session changes.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _ref
      .read(authRepositoryProvider)
      .changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

  Future<void> setAvatar(AvatarChoice choice) =>
      _update((repo) => repo.setAvatarChoice(choice));

  /// Applied before the request goes out, so the whole app switches at once.
  Future<void> setTheme(ThemePreference theme) => _updateOptimistic(
    (user) => user.theme == theme ? null : user.withTheme(theme),
    (repo) => repo.setTheme(theme),
  );

  /// Applied before the request goes out, so every text resizes at once.
  Future<void> setTextSize(TextSizePreference textSize) => _updateOptimistic(
    (user) => user.textSize == textSize ? null : user.withTextSize(textSize),
    (repo) => repo.setTextSize(textSize),
  );

  Future<void> _update(Future<AuthUser> Function(AuthRepository) call) async {
    final user = await call(_ref.read(authRepositoryProvider));
    _ref.read(authControllerProvider.notifier).replaceUser(user);
  }

  /// Puts the [patch]ed user on the session, then saves; a refusal puts the
  /// previous user back and is rethrown. A `null` patch changes nothing.
  Future<void> _updateOptimistic(
    AuthUser? Function(AuthUser) patch,
    Future<AuthUser> Function(AuthRepository) call,
  ) async {
    final previous = _ref.read(authControllerProvider).value;
    final patched = previous == null ? null : patch(previous);
    if (previous == null || patched == null) return;

    final auth = _ref.read(authControllerProvider.notifier)
      ..replaceUser(patched);
    try {
      auth.replaceUser(await call(_ref.read(authRepositoryProvider)));
    } catch (_) {
      auth.replaceUser(previous);
      rethrow;
    }
  }
}

final profileControllerProvider = Provider<ProfileController>(
  ProfileController.new,
);
