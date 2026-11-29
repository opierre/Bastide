import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/l10n/locale_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/primary_button.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/application/auth_form_controllers.dart';
import 'package:bastide/features/auth/presentation/register_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_api.dart';
import '../../support/fake_api.dart';

/// The app's own wiring: the locale comes from [localeProvider], so the
/// language segment switches the screen like it does in the app. The real,
/// debounced availability check asks [api].
Widget _wrap({
  required FakeApi api,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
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

/// Answers `/auth/availability` from [takenEmails] and [takenNames], and
/// registers anyone else.
FakeApi _api({
  Set<String> takenEmails = const {},
  Set<String> takenNames = const {},
}) => FakeApi()
  ..on('POST', '/auth/availability', (call) {
    final email = call.json['email'] as String?;
    final name = call.json['display_name'] as String?;
    return {
      'email_available': email == null ? null : !takenEmails.contains(email),
      'display_name_available': name == null
          ? null
          : !takenNames.contains(name),
    };
  })
  ..reply('POST', '/auth/register', sessionJson());

List<Map<String, dynamic>> _registered(FakeApi api) => [
  for (final call in api.callsTo('POST', '/auth/register')) call.json,
];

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
  group('#320: availability checked while typing', () {
    testWidgets(
      'a taken name and a taken e-mail show together, before any submit',
      (tester) async {
        final api = _api(
          takenEmails: {'ada@example.com'},
          takenNames: {'ada.lovelace'},
        );
        await tester.pumpWidget(_wrap(api: api));
        await tester.pumpAndSettle();

        await _fillValidForm(tester);

        expect(find.text(_emailTaken), findsOneWidget);
        expect(find.text(_nameTaken), findsOneWidget);
        expect(_submitEnabled(tester), isFalse);
        expect(_registered(api), isEmpty);
      },
    );

    testWidgets('submit waits for the check, then one tap registers', (
      tester,
    ) async {
      final api = _api();
      await tester.pumpWidget(_wrap(api: api));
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
      expect(_registered(api), hasLength(1));
    });
  });

  testWidgets('choosing English switches the screen at once', (tester) async {
    await tester.pumpWidget(_wrap(api: _api()));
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

  testWidgets('submitting registers with the chosen locale and currency', (
    tester,
  ) async {
    final api = _api();
    await tester.pumpWidget(_wrap(api: api));
    await tester.pumpAndSettle();

    await _fillValidForm(tester);

    await tester.ensureVisible(
      find.byKey(const Key('registerLocaleEnglishOption')),
    );
    await tester.tap(find.byKey(const Key('registerLocaleEnglishOption')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('registerCurrencyField')));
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

    expect(_registered(api), [
      {
        'email': 'ada@example.com',
        'password': _validPassword,
        'display_name': 'ada.lovelace',
        'locale': 'en',
        'currency': 'USD',
      },
    ]);
  });
}
