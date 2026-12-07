import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/app_info.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/auth_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/pump_panel.dart';

class _MockApiClient extends Mock implements ApiClient {}

const _user = AuthUser(
  id: 'u1',
  email: 'camille@example.com',
  displayName: 'camille',
  locale: 'fr',
  currency: 'EUR',
);

Map<String, dynamic> _userJson(String theme) => {
  'id': 'u1',
  'email': 'camille@example.com',
  'display_name': 'camille',
  'locale': 'fr',
  'currency': 'EUR',
  'avatar': 'monogram',
  'theme': theme,
  'created_at': '2026-10-09T00:00:00Z',
};

void main() {
  late _MockApiClient apiClient;

  setUp(() {
    apiClient = _MockApiClient();
    when(() => apiClient.get('/settings')).thenAnswer(
      (_) async => {
        'ai_enabled': false,
        'inference_base_url': 'http://127.0.0.1:11434/v1',
        'model_tag': null,
        'confidence_threshold': 0.8,
        'savings_rate_goal_percent': 20,
      },
    );
    when(
      () => apiClient.get('/settings/updates'),
    ).thenAnswer((_) async => {'enabled': false, 'current_version': '0.1.0'});
  });

  Widget wrap({AuthUser user = _user}) {
    when(
      () => apiClient.get('/auth/me'),
    ).thenAnswer((_) async => {'user': userJson(user)});
    // The app's real wiring: the theme and the text size follow the user.
    return panelApp(
      const Scaffold(body: SettingsScreen()),
      api: apiClient,
      overrides: [
        tokenStoreProvider.overrideWithValue(
          MemoryTokenStore()..token = 'tok-1',
        ),
        appVersionProvider.overrideWith((ref) async => '0.1.0'),
      ],
    );
  }

  Color ground(WidgetTester tester) => Theme.of(
    tester.element(find.byType(SettingsScreen)),
  ).extension<AppColors>()!.bg;

  group('Paramètres › Thème', () {
    testWidgets('picking light saves it and re-renders the app at once', (
      tester,
    ) async {
      useDesktopSurface(tester);
      when(
        () => apiClient.put('/auth/me/theme', body: {'theme': 'light'}),
      ).thenAnswer((_) async => {'user': _userJson('light')});
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsThemeLightOption')));
      await tester.pumpAndSettle();

      verify(
        () => apiClient.put('/auth/me/theme', body: {'theme': 'light'}),
      ).called(1);
      expect(ground(tester), AppColors.light.bg);
    });

    testWidgets('a refused save puts the previous theme back and says so', (
      tester,
    ) async {
      useDesktopSurface(tester);
      when(
        () => apiClient.put('/auth/me/theme', body: {'theme': 'light'}),
      ).thenThrow(Exception('offline'));
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsThemeLightOption')));
      await tester.pump();
      await tester.pump();

      expect(ground(tester), AppColors.dark.bg);
      expect(
        find.text(
          "Le thème n’a pas pu être enregistré. Rien n’a été modifié. "
          'Réessayez.',
        ),
        findsOneWidget,
      );
      // Let the toast leave.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
