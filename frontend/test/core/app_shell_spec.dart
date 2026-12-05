import 'package:bastide/core/navigation/sidebar_controller.dart';
import 'package:bastide/core/router/routes.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/app_shell.dart';
import 'package:bastide/core/window/window_providers.dart';
import 'package:bastide/core/session/auth_user.dart';
import 'package:bastide/features/transactions/application/review_count_provider.dart';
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

Widget _shell({
  required String path,
  Locale locale = const Locale('fr'),
  bool collapsed = false,
  int reviewCount = 0,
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
      apiClientProvider.overrideWithValue(_api(reviewCount: reviewCount)),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()..token = 'tok-1'),
      systemWindowButtonsProvider.overrideWithValue(systemWindowButtons),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // The router starts the session at launch; the shell reads the user
      // from it.
      home: Consumer(
        builder: (context, ref, child) {
          ref.listen(authControllerProvider, (_, _) {});
          return child!;
        },
        child: AppShell(
          currentPath: path,
          onNavigate: onNavigate ?? (_) {},
          titleBuilder: titleBuilder,
          actionsBuilder: actionsBuilder,
          // What the router injects: the review queue's count beside
          // « Transactions ».
          badges: {
            AppRoutes.transactions: reviewCountProvider.select(
              (count) => count.value ?? 0,
            ),
          },
          onSignOut: () {},
          child: const SizedBox.expand(key: Key('content')),
        ),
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
  testWidgets('Transactions carries the review count, hidden at zero', (
    tester,
  ) async {
    _useFrame(tester);
    await tester.pumpWidget(_shell(path: '/dashboard', reviewCount: 12));
    await tester.pumpAndSettle();

    final count = find.byKey(const Key('sidebarReviewCount'));
    expect(
      find.descendant(
        of: find.byKey(const Key('nav/transactions')),
        matching: count,
      ),
      findsOneWidget,
    );
    expect(tester.widget<Text>(count).data, '12');

    // A fresh scope: overrides are read once per container.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_shell(path: '/dashboard'));
    await tester.pumpAndSettle();
    expect(count, findsNothing);
  });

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
