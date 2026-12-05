import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_user.dart';

/// The signed-in user, held in core so the theme, the shell and every feature
/// read profile fields like `currency` without reaching into the auth
/// feature (the architecture skill's "core never imports features" rule).
///
/// The auth feature owns the session's lifecycle and publishes each change
/// here, the way it publishes the bearer token to `authTokenProvider`
/// (`api_client_provider.dart`). Read [currentUserProvider], never this.
class SessionUser extends Notifier<AuthUser?> {
  @override
  AuthUser? build() => null;

  void set(AuthUser? user) => state = user;
}

final sessionUserProvider = NotifierProvider<SessionUser, AuthUser?>(
  SessionUser.new,
);

/// The signed-in user, `null` when signed out or while the session restores.
final currentUserProvider = Provider<AuthUser?>((ref) {
  return ref.watch(sessionUserProvider);
});
