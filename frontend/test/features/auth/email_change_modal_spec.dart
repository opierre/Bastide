import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/auth/presentation/email_change_modal.dart';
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

const _newEmail = 'ada.lovelace@example.org';
const _password = 'correct-horse-battery-staple';

Map<String, dynamic> _userJson(String email) => {
  'id': 'u1',
  'email': email,
  'display_name': 'ada',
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
      // The email row of Settings › Profil, which opens the modal.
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

  Future<void> open(WidgetTester tester, {Locale? locale}) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(wrap(locale: locale ?? const Locale('fr')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settingsEmailButton')));
    await tester.pumpAndSettle();
  }

  Future<void> fill(
    WidgetTester tester, {
    String email = _newEmail,
    String password = _password,
  }) async {
    await tester.enterText(find.byKey(const Key('emailModalField')), email);
    await tester.enterText(
      find.byKey(const Key('emailModalPasswordField')),
      password,
    );
    await tester.pump();
  }

  void answerPut(Object Function() answer) =>
      api.reply('PUT', '/auth/me/email', answer());

  void failPut(String code) => api.on(
    'PUT',
    '/auth/me/email',
    (_) => throw ApiFailure(code: code, message: code),
  );

  testWidgets('saving trims the address, updates the session and closes', (
    tester,
  ) async {
    answerPut(() => {'user': _userJson(_newEmail)});
    await open(tester);

    await fill(tester, email: '  $_newEmail ');
    await tester.tap(find.byKey(const Key('emailModalSave')));
    await tester.pumpAndSettle();

    expect(api.callsTo('PUT', '/auth/me/email').single.json, {
      'email': _newEmail,
      'current_password': _password,
    });
    expect(find.byType(EmailChangeModal), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('settingsEmail'))).data,
      _newEmail,
    );
  });

  testWidgets('a taken address keeps the modal open with the reason', (
    tester,
  ) async {
    failPut('EMAIL_TAKEN');
    await open(tester);

    await fill(tester);
    await tester.tap(find.byKey(const Key('emailModalSave')));
    await tester.pumpAndSettle();

    expect(find.byType(EmailChangeModal), findsOneWidget);
    expect(
      find.text('Cette adresse e-mail est déjà utilisée.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('appModalSaveError')), findsNothing);
  });
}
