import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/features/auth/application/auth_form_controllers.dart';
import 'package:bastide/features/auth/presentation/login_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_auth_forms.dart';

Widget _wrap({
  required FakeLoginController controller,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [loginControllerProvider.overrideWith(() => controller)],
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
  testWidgets('submitting empty fields shows the field errors', (tester) async {
    final controller = FakeLoginController();
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    // Untouched, the form shows no error and the button is enabled.
    expect(
      find.text("L’e-mail ou le nom d’utilisateur est requis."),
      findsNothing,
    );
    expect(
      tester
          .widget<PrimaryButton>(find.byKey(const Key('loginSubmitButton')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('loginSubmitButton')));
    await tester.pumpAndSettle();

    expect(
      find.text("L’e-mail ou le nom d’utilisateur est requis."),
      findsOneWidget,
    );
    expect(find.text('Le mot de passe est requis.'), findsOneWidget);
    expect(controller.calls, isEmpty);
  });

  testWidgets(
    'a rejected pair reddens both fields and says so once, under the password',
    (tester) async {
      final controller = FakeLoginController(
        error: const ApiFailure(
          code: 'INVALID_CREDENTIALS',
          message: 'invalid credentials',
        ),
      );
      await tester.pumpWidget(_wrap(controller: controller));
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
    final controller = FakeLoginController(
      error: const ApiFailure(
        code: 'INVALID_CREDENTIALS',
        message: 'invalid credentials',
      ),
    );
    await tester.pumpWidget(
      _wrap(controller: controller, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    await _type(tester, 'ada.lovelace', 'wrong');
    await tester.tap(find.byKey(const Key('loginSubmitButton')));
    await tester.pumpAndSettle();

    expect(find.text('Wrong email, username or password.'), findsOneWidget);
  });

  testWidgets('submitting calls the controller with the typed credentials', (
    tester,
  ) async {
    final controller = FakeLoginController();
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await _type(tester, 'ada@example.com', 'secret123');
    await tester.tap(find.byKey(const Key('loginSubmitButton')));
    await tester.pumpAndSettle();

    expect(controller.calls, hasLength(1));
    expect(controller.calls.single.identifier, 'ada@example.com');
    expect(controller.calls.single.password, 'secret123');
  });

  testWidgets('a username is submitted as the identifier, like an email', (
    tester,
  ) async {
    final controller = FakeLoginController();
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await _type(tester, '  ada.lovelace ', 'secret123');
    await tester.tap(find.byKey(const Key('loginSubmitButton')));
    await tester.pumpAndSettle();

    expect(controller.calls.single.identifier, 'ada.lovelace');
  });
}
