import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/presentation/profile_section.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/desktop_surface.dart';
import '../../support/auth_api.dart';

class _MockApiClient extends Mock implements ApiClient {}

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
  late _MockApiClient apiClient;

  setUp(() => apiClient = _MockApiClient());

  Widget wrap({Locale locale = const Locale('fr')}) {
    when(
      () => apiClient.get('/auth/me'),
    ).thenAnswer((_) async => {'user': userJson(_user)});
    return ProviderScope(
      overrides: [
        tokenStoreProvider.overrideWithValue(
          MemoryTokenStore()..token = 'tok-1',
        ),
        apiClientProvider.overrideWithValue(apiClient),
      ],
      child: MaterialApp(
        locale: locale,
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // The username row of Settings › Profil, which opens the modal.
        home: const Scaffold(
          body: SingleChildScrollView(child: ProfileSection()),
        ),
      ),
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
    when(
      () => apiClient.patch('/auth/me', body: any(named: 'body')),
    ).thenAnswer((_) async => {'user': _userJson('ada.lovelace')});
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await openAndType(tester, 'Ada.Lovelace');
    await tester.tap(find.byKey(const Key('displayNameModalSave')));
    await tester.pumpAndSettle();

    verify(
      () => apiClient.patch('/auth/me', body: {'display_name': 'Ada.Lovelace'}),
    ).called(1);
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
    when(
      () => apiClient.patch('/auth/me', body: any(named: 'body')),
    ).thenThrow(const ApiFailure(code: 'DISPLAY_NAME_TAKEN', message: 'taken'));
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await openAndType(tester, 'bruno');
    await tester.tap(find.byKey(const Key('displayNameModalSave')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('displayNameModalField')), findsOneWidget);
    expect(find.text("Ce nom d’utilisateur est déjà pris."), findsOneWidget);
  });
}
