import 'package:bastide/core/storage/token_store.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';

import 'dashboard_fixtures.dart';
import 'fake_api.dart';
import 'settings_api.dart';

/// The session token kept in memory instead of the system's secure storage.
class MemoryTokenStore implements TokenStore {
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> delete() async => token = null;
}

/// A session as `/auth/login` and `/auth/register` send it.
Map<String, dynamic> sessionJson({
  String email = 'ada@example.com',
  String displayName = 'Ada',
  String locale = 'fr',
  String currency = 'EUR',
  String? recoveryCode,
}) => {
  'token': 'tok-1',
  'user': {
    'id': 'u1',
    'email': email,
    'display_name': displayName,
    'locale': locale,
    'currency': currency,
  },
  'recovery_code': recoveryCode,
};

/// An [AuthUser] as `GET /auth/me` sends it under `user`.
Map<String, dynamic> userJson(AuthUser user) => {
  'id': user.id,
  'email': user.email,
  'display_name': user.displayName,
  'locale': user.locale,
  'currency': user.currency,
  'avatar': user.avatar.wire,
  'theme': user.theme.wire,
  'text_size': user.textSize.wire,
};

/// The backend of a signed-in [user] whose app opens on an empty dashboard:
/// what the shell and its first panel read, plus logging out. The returned
/// store holds the session token, as the system keychain would.
MemoryTokenStore serveSignedInApp(FakeApi api, AuthUser user) {
  api
    ..reply('GET', '/auth/me', {'user': userJson(user)})
    ..reply('POST', '/auth/logout')
    ..reply('GET', '/accounts', <Object>[])
    ..reply('GET', '/accounts/settlement-status', {'cards': <Object>[]})
    ..reply('GET', '/dashboard/month', dashboardMonthJson())
    ..reply('GET', '/dashboard/habits', {
      'month': '2026-05',
      'days_elapsed': null,
      'months_counted': 0,
      'rows': <Object>[],
      'total_gap_minor': null,
      'currency': 'EUR',
    })
    ..fail('GET', '/recurring/upcoming')
    ..reply('GET', '/goals', <Object>[])
    ..reply('GET', '/transactions', {
      'items': <Object>[],
      'page': 1,
      'page_size': 50,
      'total': 0,
      'net_minor': 0,
    });
  serveSettings(api);
  return MemoryTokenStore()..token = 'tok-1';
}
