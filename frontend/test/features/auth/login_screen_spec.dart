import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/features/auth/presentation/login_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_api.dart';
import '../../support/fake_api.dart';

/// The login endpoint answers a session, or [rejected] the pair.
FakeApi _api({bool rejected = false}) {
  final api = FakeApi()..reply('POST', '/auth/login', sessionJson());
  if (rejected) {
    api.fail(
      'POST',
      '/auth/login',
      code: 'INVALID_CREDENTIALS',
      message: 'invalid credentials',
    );
  }
  return api;
}

Widget _wrap({
  required FakeApi api,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const LoginScreen(),
    ),
  );
}

TextField _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(Key(key)));

Color? _borderColor(WidgetTester tester, String key) {
  final border = _field(tester, key).decoration?.enabledBorder;
  return border is OutlineInputBorder ? border.borderSide.color : null;
}

Future<void> _type(
  WidgetTester tester,
  String identifier,
  String password,
) async {
  await tester.enterText(
    find.byKey(const Key('loginIdentifierField')),
    identifier,
  );
  await tester.enterText(find.byKey(const Key('loginPasswordField')), password);
}

void main() {
  testWidgets(
    'a rejected pair reddens both fields and says so once, under the password',
    (tester) async {
      await tester.pumpWidget(_wrap(api: _api(rejected: true)));
      await tester.pumpAndSettle();
      final negative = AppColors.dark.negative;

      await _type(tester, 'ada@example.com', 'wrong');
      await tester.tap(find.byKey(const Key('loginSubmitButton')));
      await tester.pumpAndSettle();

      expect(
        find.text('Identifiant ou mot de passe incorrect.'),
        findsOneWidget,
      );
      expect(_borderColor(tester, 'loginIdentifierField'), negative);
      expect(_borderColor(tester, 'loginPasswordField'), negative);
      // Under the password field, not above the form.
      expect(
        tester
            .getTopLeft(find.text('Identifiant ou mot de passe incorrect.'))
            .dy,
        greaterThan(
          tester.getBottomLeft(find.byKey(const Key('loginPasswordField'))).dy,
        ),
      );
    },
  );

  testWidgets('a rejected pair is reported in English too', (tester) async {
    await tester.pumpWidget(
      _wrap(api: _api(rejected: true), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    await _type(tester, 'ada.lovelace', 'wrong');
    await tester.tap(find.byKey(const Key('loginSubmitButton')));
    await tester.pumpAndSettle();

    expect(find.text('Wrong email, username or password.'), findsOneWidget);
  });

  testWidgets('submitting sends the typed credentials', (tester) async {
    final api = _api();
    await tester.pumpWidget(_wrap(api: api));
    await tester.pumpAndSettle();

    await _type(tester, 'ada@example.com', 'secret123');
    await tester.tap(find.byKey(const Key('loginSubmitButton')));
    await tester.pumpAndSettle();

    expect(api.lastBody('POST', '/auth/login'), {
      'identifier': 'ada@example.com',
      'password': 'secret123',
    });
  });
}
