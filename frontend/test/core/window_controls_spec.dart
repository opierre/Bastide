import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/shell/app_shell.dart';
import 'package:bastide/core/window/window_chrome.dart';
import 'package:bastide/core/window/window_providers.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:flutter/material.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/auth_api.dart';
import '../support/fake_api.dart';
import '../support/fake_ui_preferences.dart';
import '../support/fake_window_chrome.dart';
import '../support/tooltip_finder.dart';
import '../support/pump_panel.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

/// The session's user, and the review queue's count the sidebar shows.
FakeApi _api({int reviewCount = 0}) => FakeApi()
  ..reply('GET', '/auth/me', {'user': userJson(_user)})
  ..reply('GET', '/transactions', {
    'items': <Object>[],
    'page': 1,
    'page_size': 50,
    'total': reviewCount,
    'net_minor': 0,
  });

Widget _app({
  required FakeWindowChrome chrome,
  required Widget home,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  bool systemWindowButtons = false,
}) {
  return panelApp(
    home,
    api: _api(reviewCount: 0),
    locale: locale,
    theme: theme,
    overrides: [
      uiPreferencesStoreProvider.overrideWithValue(FakeUiPreferencesStore()),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()..token = 'tok-1'),
      windowChromeProvider.overrideWithValue(chrome),
      systemWindowButtonsProvider.overrideWithValue(systemWindowButtons),
    ],
  );
}

Widget _shell({
  required FakeWindowChrome chrome,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  bool systemWindowButtons = false,
}) => _app(
  chrome: chrome,
  locale: locale,
  theme: theme,
  systemWindowButtons: systemWindowButtons,
  home: AppShell(
    currentPath: '/dashboard',
    onNavigate: (_) {},
    actionsBuilder: (_) => const [
      SizedBox(key: Key('action'), width: 60, height: AppSizes.button),
    ],
    child: const SizedBox.expand(),
  ),
);

void _useFrame(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

const _minimize = Key('windowMinimize');
const _maximize = Key('windowMaximize');
const _close = Key('windowClose');

/// Lets the window's state reach the widgets: the stream delivers it after
/// the frame it was emitted in.
Future<void> _settleStatus(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  group('title bar controls', () {
    testWidgets('each control acts on the window', (tester) async {
      _useFrame(tester);
      final chrome = FakeWindowChrome();
      await tester.pumpWidget(_shell(chrome: chrome));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(_minimize));
      await tester.tap(find.byKey(_maximize));
      await tester.tap(find.byKey(_close));
      expect(chrome.calls, ['minimize', 'toggleMaximize', 'close']);
    });

    testWidgets(
      'nav icons are 20 px; the window controls stay 16 px, minimize low',
      (tester) async {
        _useFrame(tester);
        await tester.pumpWidget(_shell(chrome: FakeWindowChrome()));
        await tester.pumpAndSettle();

        Finder iconOf(Key key) =>
            find.descendant(of: find.byKey(key), matching: find.byType(Icon));
        expect(
          tester.widget<Icon>(iconOf(const Key('nav/dashboard'))).size,
          20,
        );
        for (final key in [_minimize, _maximize, _close]) {
          expect(tester.getSize(iconOf(key)), const Size.square(16));
        }
        // The minus rests on the bottom edge of the other glyphs.
        expect(
          tester.getCenter(iconOf(_minimize)).dy,
          tester.getCenter(iconOf(_close)).dy + 6.5,
        );
      },
    );

    testWidgets('a maximized window offers « Restaurer »', (tester) async {
      _useFrame(tester);
      final chrome = FakeWindowChrome();
      await tester.pumpWidget(_shell(chrome: chrome));
      await tester.pumpAndSettle();
      expect(findTooltip('Agrandir'), findsOneWidget);

      chrome.emit(const WindowStatus(maximized: true));
      await _settleStatus(tester);
      expect(findTooltip('Restaurer'), findsOneWidget);
      expect(findTooltip('Agrandir'), findsNothing);
    });
  });
}
