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

Map<String, dynamic> _userJson(String textSize) => {
  'id': 'u1',
  'email': 'camille@example.com',
  'display_name': 'camille',
  'locale': 'fr',
  'currency': 'EUR',
  'avatar': 'monogram',
  'theme': 'dark',
  'text_size': textSize,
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

  Widget wrap({AuthUser user = _user, Locale locale = const Locale('fr')}) {
    api.reply('GET', '/auth/me', {'user': userJson(user)});
    // The app's real wiring: the theme and the text size follow the user.
    return panelApp(
      const Scaffold(body: SettingsScreen()),
      api: api,
      locale: locale,
      overrides: [
        tokenStoreProvider.overrideWithValue(
          MemoryTokenStore()..token = 'tok-1',
        ),
        appVersionProvider.overrideWith((ref) async => '0.1.0'),
      ],
    );
  }

  /// How large a 13 px body text is drawn on the settings screen.
  double body(WidgetTester tester) => MediaQuery.textScalerOf(
    tester.element(find.text('Taille du texte')),
  ).scale(13);

  group('Paramètres › Taille du texte', () {
    testWidgets('a new account reads « Grand », one of two sizes', (
      tester,
    ) async {
      useDesktopSurface(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.text('Normal'), findsNothing);
      expect(find.text('Très grand'), findsOneWidget);
      expect(
        tester.getSemantics(
          find.byKey(const Key('settingsTextSizeLargeOption')),
        ),
        isSemantics(label: 'Grand', isSelected: true),
      );
      expect(body(tester), closeTo(13 * AppTextScale.large, 1e-9));
      semantics.dispose();
    });

    testWidgets('picking extra large saves it and rescales the app at once', (
      tester,
    ) async {
      useDesktopSurface(tester);
      api.reply('PUT', '/auth/me/text-size', {'user': _userJson('xlarge')});
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsTextSizeXLargeOption')));
      await tester.pumpAndSettle();

      expect(api.callsTo('PUT', '/auth/me/text-size').single.json, {
        'text_size': 'xlarge',
      });
      expect(body(tester), closeTo(13 * AppTextScale.xlarge, 1e-9));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refused save puts the previous size back and says so', (
      tester,
    ) async {
      useDesktopSurface(tester);
      api.on('PUT', '/auth/me/text-size', (_) => throw Exception('offline'));
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsTextSizeXLargeOption')));
      await tester.pump();
      await tester.pump();

      expect(body(tester), closeTo(13 * AppTextScale.large, 1e-9));
      expect(
        find.text(
          'La taille du texte n’a pas pu être enregistrée. Rien n’a été '
          'modifié. Réessayez.',
        ),
        findsOneWidget,
      );
      // Let the toast leave.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
