import 'package:bastide/core/session/current_user_provider.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/app_shell.dart';
import 'package:bastide/core/window/window_chrome.dart';
import 'package:bastide/core/window/window_providers.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/transactions/application/review_count_provider.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_ui_preferences.dart';
import '../support/fake_window_chrome.dart';
import '../support/tooltip_finder.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

Widget _app({
  required FakeWindowChrome chrome,
  required Widget home,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  bool systemWindowButtons = false,
}) {
  return ProviderScope(
    overrides: [
      uiPreferencesStoreProvider.overrideWithValue(FakeUiPreferencesStore()),
      currentUserProvider.overrideWithValue(_user),
      reviewCountProvider.overrideWith((ref) async => 0),
      windowChromeProvider.overrideWithValue(chrome),
      systemWindowButtonsProvider.overrideWithValue(systemWindowButtons),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

Widget _shell({
  required FakeWindowChrome chrome,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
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

  group('drag area', () {
    testWidgets('the empty stretch of the title bar moves the window and '
        'double-click maximizes', (tester) async {
      _useFrame(tester);
      final chrome = FakeWindowChrome();
      await tester.pumpWidget(_shell(chrome: chrome));
      await tester.pumpAndSettle();

      final bar = tester.getRect(find.byKey(const Key('appTopBar')));
      final empty = Offset(bar.center.dx, bar.center.dy);
      await tester.dragFrom(empty, const Offset(80, 20));
      expect(chrome.calls, ['drag']);

      chrome.calls.clear();
      await tester.tapAt(empty);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(empty);
      await tester.pumpAndSettle();
      expect(chrome.calls, ['toggleMaximize']);
    });
  });
}
