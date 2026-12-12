import 'package:bastide/core/app_info.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/auth_api.dart';
import '../support/desktop_surface.dart';
import '../support/fake_api.dart';
import '../support/pump_panel.dart';
import '../support/settings_api.dart';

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
  late FakeApi api;

  setUp(() {
    api = FakeApi()
      ..reply('GET', '/settings', settingsJson())
      ..reply('GET', '/settings/updates', {
        'enabled': false,
        'current_version': '0.1.0',
      });
  });

  Widget wrap({AuthUser user = _user}) {
    api.reply('GET', '/auth/me', {'user': userJson(user)});
    // The app's real wiring: the theme and the text size follow the user.
    return panelApp(
      const Scaffold(body: SettingsScreen()),
      api: api,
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
      api.reply('PUT', '/auth/me/theme', {'user': _userJson('light')});
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsThemeLightOption')));
      await tester.pumpAndSettle();

      expect(api.callsTo('PUT', '/auth/me/theme').single.json, {
        'theme': 'light',
      });
      expect(ground(tester), AppColors.light.bg);
    });

    testWidgets('a refused save puts the previous theme back and says so', (
      tester,
    ) async {
      useDesktopSurface(tester);
      api.on('PUT', '/auth/me/theme', (_) => throw Exception('offline'));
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

  // WCAG 1.4.11: an unchecked checkbox, an off toggle and a field border
  // stay visible on every ground a control sits on, in both themes.
  test('control borders keep 3:1 against their grounds in both themes', () {
    double ratio(Color a, Color b) {
      final (la, lb) = (a.computeLuminance(), b.computeLuminance());
      return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
    }

    for (final c in [AppColors.dark, AppColors.light]) {
      for (final ground in [c.bg, c.rail, c.surface, c.field, c.hover]) {
        expect(ratio(c.controlBorder, ground), greaterThanOrEqualTo(3));
      }
    }
  });
}
