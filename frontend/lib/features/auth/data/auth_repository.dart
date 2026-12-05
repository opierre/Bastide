import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_client_provider.dart';
import '../../../core/session/auth_user.dart';
import '../../../core/session/avatar_choice.dart';
import '../domain/avatar_picture.dart';
import '../../../core/session/text_size_preference.dart';
import '../../../core/session/theme_preference.dart';

/// The session a successful register/login/reset call returns: a bearer token
/// plus the user it belongs to.
class AuthSession {
  const AuthSession({
    required this.token,
    required this.user,
    this.recoveryCode,
  });

  final String token;
  final AuthUser user;

  /// The plaintext recovery code, set only by register and password reset —
  /// the one moment it exists unhashed, so it must be shown to the user now.
  final String? recoveryCode;
}

/// Calls the `/auth` endpoints and maps the wire JSON to domain models.
/// The only place in the auth feature that knows the response shape —
/// see the flutter-frontend skill's data-layer rule. `ApiClient` already
/// maps the `{error:{code,message}}` envelope to [ApiFailure], so failures
/// simply propagate.
class AuthRepository {
  AuthRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<AuthSession> register({
    required String email,
    required String password,
    required String displayName,
    required String locale,
    required String currency,
  }) async {
    final json = await _apiClient.post(
      '/auth/register',
      body: {
        'email': email,
        'password': password,
        'display_name': displayName,
        'locale': locale,
        'currency': currency,
      },
    );
    return _parseSession(json as Map<String, dynamic>);
  }

  /// Whether [email] and [displayName] are still free to register. Either
  /// may be left out; its answer is then `null`.
  Future<({bool? email, bool? displayName})> checkAvailability({
    String? email,
    String? displayName,
  }) async {
    final json =
        await _apiClient.post(
              '/auth/availability',
              body: {'email': ?email, 'display_name': ?displayName},
            )
            as Map<String, dynamic>;
    return (
      email: json['email_available'] as bool?,
      displayName: json['display_name_available'] as bool?,
    );
  }

  /// Signs in with [identifier]: the email or the display name.
  Future<AuthSession> login({
    required String identifier,
    required String password,
  }) async {
    final json = await _apiClient.post(
      '/auth/login',
      body: {'identifier': identifier, 'password': password},
    );
    return _parseSession(json as Map<String, dynamic>);
  }

  /// Sets a new password with the recovery code. [identifier] is the email or
  /// the display name. The code is spent: the returned session carries its
  /// replacement.
  Future<AuthSession> resetPassword({
    required String identifier,
    required String recoveryCode,
    required String newPassword,
  }) async {
    final json = await _apiClient.post(
      '/auth/password-reset',
      body: {
        'identifier': identifier,
        'recovery_code': recoveryCode,
        'new_password': newPassword,
      },
    );
    return _parseSession(json as Map<String, dynamic>);
  }

  /// Replaces the signed-in user's recovery code after re-checking [password].
  Future<String> regenerateRecoveryCode({required String password}) async {
    final json =
        await _apiClient.post(
              '/auth/recovery-code',
              body: {'password': password},
            )
            as Map<String, dynamic>;
    return json['recovery_code'] as String;
  }

  /// Changes the signed-in user's password after re-checking
  /// [currentPassword]. This session stays open; the backend signs the user's
  /// other sessions out. The recovery code is unchanged.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _apiClient.put(
      '/auth/me/password',
      body: {'current_password': currentPassword, 'new_password': newPassword},
    );
  }

  /// Changes the signed-in user's email, which is also a login identifier,
  /// after re-checking [currentPassword]. Every session stays open.
  Future<AuthUser> changeEmail({
    required String email,
    required String currentPassword,
  }) async {
    final json =
        await _apiClient.put(
              '/auth/me/email',
              body: {'email': email, 'current_password': currentPassword},
            )
            as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Changes the signed-in user's display name, which is also their username.
  Future<AuthUser> updateProfile({required String displayName}) async {
    final json =
        await _apiClient.patch('/auth/me', body: {'display_name': displayName})
            as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Makes the monogram or a preset the signed-in user's avatar. The backend
  /// drops an uploaded picture in the same step.
  Future<AuthUser> setAvatarChoice(AvatarChoice choice) async {
    final json =
        await _apiClient.put(
              '/auth/me/avatar-choice',
              body: {'avatar': choice.wire},
            )
            as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Makes [theme] the signed-in user's theme.
  Future<AuthUser> setTheme(ThemePreference theme) async {
    final json =
        await _apiClient.put('/auth/me/theme', body: {'theme': theme.wire})
            as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Makes [textSize] the signed-in user's text size.
  Future<AuthUser> setTextSize(TextSizePreference textSize) async {
    final json =
        await _apiClient.put(
              '/auth/me/text-size',
              body: {'text_size': textSize.wire},
            )
            as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Makes [bytes] the signed-in user's avatar picture. The backend re-encodes
  /// it and refuses a file too large or of the wrong type.
  Future<AuthUser> uploadAvatar(Uint8List bytes) async {
    final json =
        await _apiClient.putMultipart(
              '/auth/me/avatar',
              fileField: 'file',
              fileName: 'avatar.png',
              fileBytes: bytes,
            )
            as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Drops the picture; the backend brings back the default it replaced.
  Future<AuthUser> removeAvatar() async {
    final json =
        await _apiClient.delete('/auth/me/avatar') as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  /// Fetches the avatar picture. Passing the [etag] of the copy already held
  /// returns `null` when that copy is still current.
  Future<AvatarPicture?> fetchAvatar({String? etag}) async {
    final response = await _apiClient.getBytes(
      '/auth/me/avatar',
      ifNoneMatch: etag,
    );
    if (response.statusCode == 304) return null;
    return AvatarPicture(bytes: response.bytes, etag: response.headers['etag']);
  }

  Future<void> logout() async {
    await _apiClient.post('/auth/logout');
  }

  Future<AuthUser> me() async {
    final json = await _apiClient.get('/auth/me') as Map<String, dynamic>;
    return _parseUser(json['user'] as Map<String, dynamic>);
  }

  AuthSession _parseSession(Map<String, dynamic> json) => AuthSession(
    token: json['token'] as String,
    user: _parseUser(json['user'] as Map<String, dynamic>),
    recoveryCode: json['recovery_code'] as String?,
  );

  AuthUser _parseUser(Map<String, dynamic> json) => AuthUser(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: json['display_name'] as String,
    locale: json['locale'] as String,
    currency: json['currency'] as String,
    avatar: AvatarChoice.fromWire(json['avatar'] as String?),
    theme: ThemePreference.fromWire(json['theme'] as String?),
    textSize: TextSizePreference.fromWire(json['text_size'] as String?),
  );
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});
