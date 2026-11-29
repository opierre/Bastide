import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/l10n/locale_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/features/auth/application/auth_form_controllers.dart';
import 'package:bastide/features/auth/presentation/register_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/fake_auth_forms.dart';

/// The app's own wiring: the locale comes from [localeProvider], so the
/// language segment switches the screen like it does in the app.
/// The availability checks answer at once from [availability] unless
/// [apiClient] is given: then the real, debounced controller asks it.
Widget _wrap({
  required FakeRegisterController controller,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  FakeRegisterAvailabilityController? availability,
  ApiClient? apiClient,
}) {
  return ProviderScope(
    overrides: [
      registerControllerProvider.overrideWith(() => controller),
      if (apiClient != null)
        apiClientProvider.overrideWithValue(apiClient)
      else
        registerAvailabilityProvider.overrideWith(
          () => availability ?? FakeRegisterAvailabilityController(),
        ),
      localeProvider.overrideWith(() => _FixedLocale(locale)),
    ],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        locale: ref.watch(localeProvider),
        theme: theme ?? AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const RegisterScreen(),
      ),
    ),
  );
}

class _MockApiClient extends Mock implements ApiClient {}

class _FixedLocale extends LocaleController {
  _FixedLocale(this.initial);

  final Locale initial;

  @override
  Locale build() => initial;
}

const _validPassword = 'correct-horse-7';

Future<void> _fillValidForm(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const Key('registerDisplayNameField')),
    'ada.lovelace',
  );
  await tester.enterText(
    find.byKey(const Key('registerEmailField')),
    'ada@example.com',
  );
  await tester.enterText(
    find.byKey(const Key('registerPasswordField')),
    _validPassword,
  );
  // Lets a real availability check's debounce run out.
  await tester.pump(registerAvailabilityDebounce);
  await tester.pumpAndSettle();
}

const _emailTaken = 'Cet e-mail a déjà un compte. Connectez-vous.';
const _nameTaken = "Ce nom d’utilisateur est déjà pris.";

/// Answers `/auth/availability` from [takenEmails] and [takenNames], or
/// fails with [failure].
_MockApiClient _availabilityApi({
  Set<String> takenEmails = const {},
  Set<String> takenNames = const {},
  Object? failure,
}) {
  final apiClient = _MockApiClient();
  when(
    () => apiClient.post('/auth/availability', body: any(named: 'body')),
  ).thenAnswer((invocation) async {
    if (failure != null) throw failure;
    final body = invocation.namedArguments[#body] as Map<String, dynamic>;
    final email = body['email'] as String?;
    final name = body['display_name'] as String?;
    return {
      'email_available': email == null ? null : !takenEmails.contains(email),
      'display_name_available': name == null
          ? null
          : !takenNames.contains(name),
    };
  });
  return apiClient;
}

Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('registerSubmitButton')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('registerSubmitButton')));
  await tester.pumpAndSettle();
}

bool _submitEnabled(WidgetTester tester) =>
    tester
        .widget<PrimaryButton>(find.byKey(const Key('registerSubmitButton')))
        .onPressed !=
    null;

void main() {
  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  group('#320: availability checked while typing', () {
    testWidgets(
      'a taken name and a taken e-mail show together, before any submit',
      (tester) async {
        final controller = FakeRegisterController();
        await tester.pumpWidget(
          _wrap(
            controller: controller,
            apiClient: _availabilityApi(
              takenEmails: {'ada@example.com'},
              takenNames: {'ada.lovelace'},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await _fillValidForm(tester);

        expect(find.text(_emailTaken), findsOneWidget);
        expect(find.text(_nameTaken), findsOneWidget);
        expect(_submitEnabled(tester), isFalse);
        expect(controller.calls, isEmpty);
      },
    );

    testWidgets('submit waits for the check, then one tap registers', (
      tester,
    ) async {
      final controller = FakeRegisterController();
      await tester.pumpWidget(
        _wrap(controller: controller, apiClient: _availabilityApi()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('registerDisplayNameField')),
        'ada.lovelace',
      );
      await tester.enterText(
        find.byKey(const Key('registerEmailField')),
        'ada@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('registerPasswordField')),
        _validPassword,
      );
      await tester.pump();
      // Still checking: not yet valid.
      expect(_submitEnabled(tester), isFalse);

      await tester.pump(registerAvailabilityDebounce);
      await tester.pumpAndSettle();
      expect(_submitEnabled(tester), isTrue);

      await _tapSubmit(tester);
      expect(controller.calls, hasLength(1));
    });
  });

  testWidgets('a short password left behind turns into « Encore n »', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(controller: FakeRegisterController()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('registerPasswordField')));
    await tester.enterText(
      find.byKey(const Key('registerPasswordField')),
      'short-pw',
    );
    await tester.pumpAndSettle();
    // Still typing: guidance, not an error.
    expect(find.text('12 caractères minimum.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('registerEmailField')));
    await tester.pumpAndSettle();

    expect(find.text('Encore 4 caractères.'), findsOneWidget);
    final border =
        tester
                .widget<TextField>(
                  find.byKey(const Key('registerPasswordField')),
                )
                .decoration
                ?.enabledBorder
            as OutlineInputBorder?;
    expect(border?.borderSide.color, AppColors.dark.negative);
    expect(_submitEnabled(tester), isFalse);
  });

  testWidgets('a malformed name is flagged and keeps submit disabled', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(controller: FakeRegisterController()));
    await tester.pumpAndSettle();

    await _fillValidForm(tester);
    expect(_submitEnabled(tester), isTrue);

    await tester.enterText(
      find.byKey(const Key('registerDisplayNameField')),
      'Ada@Lovelace',
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        '3 à 32 caractères : lettres sans accent, chiffres, espaces, '
        '« . », « _ » ou « - ».',
      ),
      findsOneWidget,
    );
    expect(_submitEnabled(tester), isFalse);
  });

  testWidgets('choosing English switches the screen at once', (tester) async {
    await tester.pumpWidget(_wrap(controller: FakeRegisterController()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('registerLocaleEnglishOption')),
    );
    await tester.tap(find.byKey(const Key('registerLocaleEnglishOption')));
    await tester.pumpAndSettle();

    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Display name'), findsNothing);
    expect(find.text('EUR, euro'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets(
    'submitting calls the controller with the chosen locale and currency',
    (tester) async {
      final controller = FakeRegisterController();
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await _fillValidForm(tester);

      await tester.ensureVisible(
        find.byKey(const Key('registerLocaleEnglishOption')),
      );
      await tester.tap(find.byKey(const Key('registerLocaleEnglishOption')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('registerCurrencyField')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('registerCurrencyField')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.ancestor(
          of: find.text('USD, US dollar'),
          matching: find.byType(MenuItemButton),
        ),
      );
      await tester.pumpAndSettle();

      await _tapSubmit(tester);

      expect(controller.calls, hasLength(1));
      final call = controller.calls.single;
      expect(call.email, 'ada@example.com');
      expect(call.password, _validPassword);
      expect(call.displayName, 'ada.lovelace');
      expect(call.locale, 'en');
      expect(call.currency, 'USD');
    },
  );
}
