import 'package:bastide/core/navigation/sidebar_controller.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/app_shell.dart';
import 'package:bastide/core/window/window_providers.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_sidebar.dart';
import '../support/auth_api.dart';
import '../support/fake_api.dart';
import '../support/fake_ui_preferences.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

/// The session's user.
FakeApi _api() =>
    FakeApi()..reply('GET', '/auth/me', {'user': userJson(_user)});

Widget _shell({
  required String path,
  Locale locale = const Locale('fr'),
  bool collapsed = false,
  ThemeData? theme,
  TopBarTitleBuilder? titleBuilder,
  TopBarActionsBuilder? actionsBuilder,
  ValueChanged<String>? onNavigate,
  bool systemWindowButtons = false,
}) {
  return ProviderScope(
    overrides: [
      uiPreferencesStoreProvider.overrideWithValue(FakeUiPreferencesStore()),
      if (collapsed)
        sidebarCollapsedProvider.overrideWith(FakeCollapsedSidebar.new),
      apiClientProvider.overrideWithValue(_api()),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()..token = 'tok-1'),
      systemWindowButtonsProvider.overrideWithValue(systemWindowButtons),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AppShell(
        currentPath: path,
        onNavigate: onNavigate ?? (_) {},
        titleBuilder: titleBuilder,
        actionsBuilder: actionsBuilder,
        child: const SizedBox.expand(key: Key('content')),
      ),
    ),
  );
}

/// The frame the layout invariant is measured against (`docs/design/00` §5).
void _useFrame(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Finder _inTopBar(Finder finder) =>
    find.descendant(of: find.byKey(const Key('appTopBar')), matching: finder);

void main() {
  testWidgets('a crumb leads back to the parent, then the title', (
    tester,
  ) async {
    _useFrame(tester);
    var crumbTaps = 0;
    await tester.pumpWidget(
      _shell(
        path: '/accounts/acc-1',
        titleBuilder: (_) => TitleBarTitle(
          title: 'Compte courant',
          crumb: TitleBarCrumb(label: 'Comptes', onTap: () => crumbTaps++),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final crumb = _inTopBar(find.byKey(const Key('titleBarCrumb')));
    final title = _inTopBar(find.text('Compte courant'));
    expect(tester.getTopLeft(crumb).dx, lessThan(tester.getTopLeft(title).dx));
    expect(_inTopBar(find.text('/')), findsOneWidget);

    await tester.tap(crumb);
    expect(crumbTaps, 1);
  });

  testWidgets('the user row opens Se déconnecter only, no Paramètres', (
    tester,
  ) async {
    _useFrame(tester);
    await tester.pumpWidget(_shell(path: '/dashboard'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('userMenuButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('userMenuLogoutItem')), findsOneWidget);
    expect(find.byKey(const Key('userMenuSettingsItem')), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);
  });
}
