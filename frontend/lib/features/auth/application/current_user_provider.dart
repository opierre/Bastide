import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_user.dart';
import 'auth_controller.dart';

/// The signed-in user, `null` while signed out. Published through `auth.dart`
/// so other features read profile fields like `currency` without reaching
/// into the session controller.
final currentUserProvider = Provider<AuthUser?>((ref) {
  return ref.watch(authControllerProvider).value;
});
