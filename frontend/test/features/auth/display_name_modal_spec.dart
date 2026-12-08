import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/presentation/profile_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/auth_api.dart';
import '../../support/pump_panel.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'ada',
  locale: 'fr',
  currency: 'EUR',
);

Map<String, dynamic> _userJson(String displayName) => {
  'id': 'u1',
  'email': 'ada@example.com',
  'display_name': displayName,
  'locale': 'fr',
  'currency': 'EUR',
  'created_at': '2026-10-09T00:00:00Z',
};

void main() {
  late FakeApi api;

  setUp(() => api = FakeApi());

  Widget wrap({Locale locale = const Locale('fr')}) {
    api.reply('GET', '/auth/me', {'user': userJson(_user)});
    return panelApp(
      // The username row of Settings › Profil, which opens the modal.
      const Scaffold(body: SingleChildScrollView(child: ProfileSection())),
      api: api,
      locale: locale,
      overrides: [
        tokenStoreProvider.overrideWithValue(
          MemoryTokenStore()..token = 'tok-1',
        ),
      ],
    );
  }

  Future<void> openAndType(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(const Key('settingsDisplayNameButton')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('displayNameModalField')),
      name,
    );
    await tester.pump();
  }

  testWidgets('saving a new name updates the session and closes the modal', (
    tester,
  ) async {
    useDesktopSurface(tester);
    api.reply('PATCH', '/auth/me', {'user': _userJson('ada.lovelace')});
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await openAndType(tester, 'Ada.Lovelace');
    await tester.tap(find.byKey(const Key('displayNameModalSave')));
    await tester.pumpAndSettle();

    expect(api.callsTo('PATCH', '/auth/me').single.json, {
      'display_name': 'Ada.Lovelace',
    });
    expect(find.byKey(const Key('displayNameModalField')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('settingsDisplayName'))).data,
      'ada.lovelace',
    );
  });

  testWidgets('a taken name keeps the modal open with the reason', (
    tester,
  ) async {
    useDesktopSurface(tester);
    api.on(
      'PATCH',
      '/auth/me',
      (_) =>
          throw const ApiFailure(code: 'DISPLAY_NAME_TAKEN', message: 'taken'),
    );
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await openAndType(tester, 'bruno');
    await tester.tap(find.byKey(const Key('displayNameModalSave')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('displayNameModalField')), findsOneWidget);
    expect(find.text("Ce nom d’utilisateur est déjà pris."), findsOneWidget);
  });
}
