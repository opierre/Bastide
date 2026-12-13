import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/l10n/locale_provider.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/avatar_choice.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/auth/presentation/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'support/auth_api.dart';
import 'support/dashboard_fixtures.dart';
import 'support/fake_api.dart';
import 'support/fake_backend.dart';
import 'support/fake_ui_preferences.dart';
import 'package:bastide/core/widgets/app_icon.dart';

const _signedInUser = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

/// The whole app, signed in, on a faked backend.
List<Override> get _authenticatedOverrides => _signedIn(FakeApi());

List<Override> _signedIn(FakeApi api) => [
  backendControllerProvider.overrideWith(ReadyBackendController.new),
  apiClientProvider.overrideWithValue(api),
  tokenStoreProvider.overrideWithValue(serveSignedInApp(api, _signedInUser)),
];

/// The frame is specified at 1440×900 (docs/design/00 §Layout invariant), and
/// the top bar's contextual controls are sized for it. Testing the chrome at
/// flutter_test's default 800×600 would assert against a window size the design
/// does not target.
void _useDesignViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The sidebar's user row carries the avatar, the display name and the
/// chevron only: the email adds nothing in a local, single-user app. The name
/// sits on the row's vertical centre.
void _expectUserPillShowsNameOnly(WidgetTester tester) {
  final pill = find.byKey(const Key('userMenuButton'));
  final name = find.descendant(
    of: pill,
    matching: find.text(_signedInUser.displayName),
  );
  expect(name, findsOneWidget);
  expect(
    find.descendant(of: pill, matching: find.text(_signedInUser.email)),
    findsNothing,
  );
  expect(
    find.descendant(of: pill, matching: _byAppIcon(AppIcons.chevronsUpDown)),
    findsOneWidget,
  );
  expect(
    tester.getCenter(name).dy,
    moreOrLessEquals(tester.getCenter(pill).dy, epsilon: 1),
  );
}

void main() {
  testWidgets('Ctrl+B collapses the sidebar and the choice is saved', (
    tester,
  ) async {
    _useDesignViewport(tester);
    final store = FakeUiPreferencesStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._authenticatedOverrides,
          uiPreferencesStoreProvider.overrideWithValue(store),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();

    double railWidth() =>
        tester.getSize(find.byKey(const Key('appNavRail'))).width;
    expect(railWidth(), AppSizes.sidebar);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(railWidth(), AppSizes.sidebarCollapsed);
    // The label is gone but the destination itself is not — the collapsed rail
    // is icon-only, never a shorter menu.
    expect(find.text('Comptes'), findsNothing);
    expect(_byAppIcon(AppIcons.wallet), findsOneWidget);
    expect(_byAppIcon(AppIcons.lock), findsOneWidget);
    // The rail icons sit on whole pixels: a half-pixel offset blurs them.
    final iconLeft = tester.getTopLeft(_byAppIcon(AppIcons.wallet)).dx;
    expect(iconLeft, iconLeft.roundToDouble());
    expect(store.writes, [true]);
  });

  testWidgets('tapping a nav item swaps the content region, not the chrome', (
    tester,
  ) async {
    _useDesignViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._authenticatedOverrides,
          uiPreferencesStoreProvider.overrideWithValue(
            FakeUiPreferencesStore(),
          ),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Comptes'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('screen-accounts')), findsOneWidget);
    expect(find.byKey(const Key('screen-dashboard')), findsNothing);
    expect(find.byKey(const Key('appNavRail')), findsOneWidget);
    expect(find.byKey(const Key('appTopBar')), findsOneWidget);
  });

  testWidgets('Transactions carries the review count, hidden at zero', (
    tester,
  ) async {
    _useDesignViewport(tester);
    Future<void> pumpWithQueue(int waiting) async {
      final api = FakeApi();
      final overrides = _signedIn(api);
      api.reply('GET', '/transactions', {
        'items': <Object>[],
        'page': 1,
        'page_size': 50,
        'total': waiting,
        'net_minor': 0,
      });
      // A fresh scope: overrides are read once per container.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides,
            uiPreferencesStoreProvider.overrideWithValue(
              FakeUiPreferencesStore(),
            ),
          ],
          child: const BastideApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpWithQueue(12);
    final count = find.byKey(const Key('sidebarReviewCount'));
    expect(
      find.descendant(
        of: find.byKey(const Key('nav/transactions')),
        matching: count,
      ),
      findsOneWidget,
    );
    expect(tester.widget<Text>(count).data, '12');

    await pumpWithQueue(0);
    expect(count, findsNothing);
  });

  testWidgets('renders under en without missing localized keys', (
    tester,
  ) async {
    _useDesignViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._authenticatedOverrides,
          uiPreferencesStoreProvider.overrideWithValue(
            FakeUiPreferencesStore(),
          ),
          localeProvider.overrideWith(() => _EnLocaleController()),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Accounts'), findsOneWidget);
    _expectUserPillShowsNameOnly(tester);
    expect(tester.takeException(), isNull);
  });

  group('user menu', () {
    late FakeApi api;

    Future<void> pumpApp(WidgetTester tester) async {
      _useDesignViewport(tester);
      api = FakeApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uiPreferencesStoreProvider.overrideWithValue(
              FakeUiPreferencesStore(),
            ),
            ..._signedIn(api),
          ],
          child: const BastideApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String itemKey) async {
      await tester.tap(find.byKey(const Key('userMenuButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(itemKey)));
      await tester.pumpAndSettle();
    }

    testWidgets('the pill follows a new avatar choice at once', (tester) async {
      await pumpApp(tester);
      final pillPreset = find.descendant(
        of: find.byKey(const Key('userMenuButton')),
        matching: find.byKey(const Key('userAvatarPreset')),
      );
      expect(pillPreset, findsNothing);

      // What a saved avatar choice hands the session.
      ProviderScope.containerOf(
            tester.element(find.byKey(const Key('userMenuButton'))),
          )
          .read(authControllerProvider.notifier)
          .replaceUser(
            const AuthUser(
              id: 'u1',
              email: 'ada@example.com',
              displayName: 'Ada',
              locale: 'fr',
              currency: 'EUR',
              avatar: PresetChoice(AvatarPreset.cat3),
            ),
          );
      await tester.pumpAndSettle();

      expect(pillPreset, findsOneWidget);
    });

    testWidgets('log out ends the session and returns to the login screen', (
      tester,
    ) async {
      await pumpApp(tester);

      await choose(tester, 'userMenuLogoutItem');

      expect(api.callsTo('POST', '/auth/logout'), hasLength(1));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byKey(const Key('appTopBar')), findsNothing);
    });

    Future<void> logOutThenSignInAsBob(WidgetTester tester) async {
      await choose(tester, 'userMenuLogoutItem');
      api.reply(
        'POST',
        '/auth/login',
        sessionJson(email: 'bob@example.com', displayName: 'Bob'),
      );
      await tester.enterText(
        find.byKey(const Key('loginIdentifierField')),
        'bob@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('loginPasswordField')),
        'correct horse',
      );
      await tester.tap(find.byKey(const Key('loginSubmitButton')));
      await tester.pumpAndSettle();
    }

    testWidgets('after a logout, the next user sees their own dashboard', (
      tester,
    ) async {
      await pumpApp(tester);
      // Ada's month is empty.
      expect(find.text('Aucune donnée pour ce mois'), findsOneWidget);

      api.reply('GET', '/dashboard/month', dashboardMonthJson(hasData: true));
      await logOutThenSignInAsBob(tester);

      expect(find.byKey(const Key('screen-dashboard')), findsOneWidget);
      expect(api.callsTo('GET', '/dashboard/month'), hasLength(2));
      expect(find.text('Aucune donnée pour ce mois'), findsNothing);
    });

    testWidgets('after a logout, the next user starts with no search', (
      tester,
    ) async {
      await pumpApp(tester);
      api.reply('GET', '/categories', <Object>[]);
      await tester.tap(find.byKey(const Key('nav/transactions')));
      await tester.pumpAndSettle();
      final search = find.descendant(
        of: find.byKey(const Key('transactionsSearchField')),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'loyer');
      await tester.pumpAndSettle();

      await logOutThenSignInAsBob(tester);
      await tester.tap(find.byKey(const Key('nav/transactions')));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(api.callsTo('GET', '/transactions').last.query?['q'], isNull);
    });
  });
}

class _EnLocaleController extends LocaleController {
  @override
  Locale build() => const Locale('en');
}

/// An [AppIcon] of [icon]: it renders the master for its size, so
/// `find.byIcon` would only match the 20 px one.
Finder _byAppIcon(IconData icon) =>
    find.byWidgetPredicate((w) => w is AppIcon && w.icon == icon);
