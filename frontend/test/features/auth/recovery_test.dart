import 'dart:io';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/router/app_router.dart';
import 'package:bastide/core/storage/token_store.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/app_modal.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/application/recovery_controllers.dart';
import 'package:bastide/features/auth/presentation/forgot_password_screen.dart';
import 'package:bastide/features/auth/presentation/recovery_code_modal.dart';
import 'package:bastide/features/auth/presentation/recovery_code_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _MockTokenStore extends Mock implements TokenStore {}

/// Records what « Enregistrer dans un fichier » writes, with no save dialog.
class _FakeRecoveryCodeFiles implements RecoveryCodeFiles {
  final saved = <(String, String)>[];
  bool cancel = false;
  bool fail = false;

  @override
  Future<String?> save({
    required String suggestedName,
    required String contents,
  }) async {
    if (fail) throw const FileSystemException('read-only');
    if (cancel) return null;
    saved.add((suggestedName, contents));
    return '/tmp/$suggestedName';
  }
}

const _code = '7K2M-QX9D-4HPA-T0RV-8ZNC';
const _newCode = 'B3WE-9FJS-K2XQ-M7PD-1RNA';
const _strongPassword = 'Nouveau-mot-2-passe';

Map<String, dynamic> _sessionJson({String code = _code}) => {
  'token': 'tok-1',
  'user': {
    'id': 'u1',
    'email': 'ada@example.com',
    'display_name': 'Ada',
    'locale': 'fr',
    'currency': 'EUR',
  },
  'recovery_code': code,
};

void main() {
  late _MockApiClient apiClient;
  late _MockTokenStore tokenStore;
  late ProviderContainer container;
  late _FakeRecoveryCodeFiles files;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    apiClient = _MockApiClient();
    tokenStore = _MockTokenStore();
    files = _FakeRecoveryCodeFiles();
    when(() => tokenStore.read()).thenAnswer((_) async => null);
    when(() => tokenStore.write(any())).thenAnswer((_) async {});
    when(() => tokenStore.delete()).thenAnswer((_) async {});
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(apiClient),
        tokenStoreProvider.overrideWithValue(tokenStore),
        recoveryCodeFilesProvider.overrideWithValue(files),
      ],
    );
    addTearDown(container.dispose);
  });

  Widget wrap(
    Widget child, {
    Locale locale = const Locale('fr'),
    ThemeData? theme,
  }) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        theme: theme ?? AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
  }

  group('forgot password screen', () {
    Future<void> fillAndSubmit(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const Key('resetIdentifierField')),
        'ada@example.com',
      );
      await tester.enterText(find.byKey(const Key('resetCodeField')), _code);
      await tester.enterText(
        find.byKey(const Key('resetPasswordField')),
        _strongPassword,
      );
      await tester.enterText(
        find.byKey(const Key('resetConfirmField')),
        _strongPassword,
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('resetSubmitButton')));
      await tester.tap(find.byKey(const Key('resetSubmitButton')));
      await tester.pumpAndSettle();
    }

    testWidgets('a matching code signs in with the replacement code pending', (
      tester,
    ) async {
      when(
        () => apiClient.post('/auth/password-reset', body: any(named: 'body')),
      ).thenAnswer((_) async => _sessionJson(code: _newCode));
      await tester.pumpWidget(wrap(const ForgotPasswordScreen()));
      await tester.pumpAndSettle();

      await fillAndSubmit(tester);

      verify(
        () => apiClient.post(
          '/auth/password-reset',
          body: {
            'identifier': 'ada@example.com',
            'recovery_code': _code,
            'new_password': _strongPassword,
          },
        ),
      ).called(1);
      expect(container.read(authControllerProvider).value?.id, 'u1');
      expect(container.read(pendingRecoveryCodeProvider), _newCode);
      verify(() => tokenStore.write('tok-1')).called(1);
    });

    testWidgets('a wrong code is said under the code field, not on the session', (
      tester,
    ) async {
      when(
        () => apiClient.post('/auth/password-reset', body: any(named: 'body')),
      ).thenThrow(
        const ApiFailure(code: 'INVALID_RECOVERY_CODE', message: 'nope'),
      );
      await tester.pumpWidget(wrap(const ForgotPasswordScreen()));
      await tester.pumpAndSettle();

      await fillAndSubmit(tester);

      // Said once, under the code field: no banner.
      expect(
        find.text(
          'Identifiant ou code de récupération incorrect. Vérifiez le code et réessayez.',
        ),
        findsOneWidget,
      );
      expect(container.read(authControllerProvider).hasError, isFalse);
      expect(container.read(pendingRecoveryCodeProvider), isNull);
    });
  });

  group('recovery code screen', () {
    testWidgets('« J’ai noté ce code » releases the pending code', (
      tester,
    ) async {
      container.read(pendingRecoveryCodeProvider.notifier).show(_code);
      await tester.pumpWidget(wrap(const RecoveryCodeScreen()));
      await tester.pumpAndSettle();

      expect(find.text(_code), findsOneWidget);
      expect(
        find.text(
          'Notez ce code et gardez-le en lieu sûr : il ne sera plus affiché.',
        ),
        findsOneWidget,
      );
      expect(container.read(pendingRecoveryCodeProvider), _code);

      await tester.ensureVisible(
        find.byKey(const Key('recoveryCodeContinueButton')),
      );
      await tester.tap(find.byKey(const Key('recoveryCodeContinueButton')));
      await tester.pump();

      expect(container.read(pendingRecoveryCodeProvider), isNull);
    });
  });

  group('router', () {
    Future<GoRouter> pumpRouter(WidgetTester tester) async {
      final router = container.read(appRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            locale: const Locale('fr'),
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('the forgot-password screen is reachable signed out', (
      tester,
    ) async {
      final router = await pumpRouter(tester);

      await tester.tap(find.byKey(const Key('goToForgotPasswordButton')));
      await tester.pumpAndSettle();

      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        ForgotPasswordScreen.path,
      );
    });
  });

  group('settings regeneration modal', () {
    Future<void> open(WidgetTester tester, {Locale? locale}) async {
      await tester.pumpWidget(
        wrap(
          // The modal as the recovery code row opens it.
          Builder(
            builder: (context) => TextButton(
              key: const Key('settingsRecoveryButton'),
              onPressed: () => showAppModal<void>(
                context: context,
                builder: (_) => const RegenerateRecoveryCodeModal(),
              ),
              child: const Text('open'),
            ),
          ),
          locale: locale ?? const Locale('fr'),
        ),
      );
      await tester.tap(find.byKey(const Key('settingsRecoveryButton')));
      await tester.pumpAndSettle();
    }

    Future<void> openAndSubmit(
      WidgetTester tester,
      String password, {
      Locale? locale,
    }) async {
      await open(tester, locale: locale);
      await tester.enterText(
        find.byKey(const Key('recoveryModalPasswordField')),
        password,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('recoveryModalGenerate')));
      await tester.pumpAndSettle();
    }

    void answerCode() => when(
      () => apiClient.post('/auth/recovery-code', body: any(named: 'body')),
    ).thenAnswer((_) async => {'recovery_code': _newCode});

    double frameWidth(WidgetTester tester) =>
        tester.getSize(find.byKey(const Key('appModalFrame'))).width;

    testWidgets('the right password shows the new code once', (tester) async {
      answerCode();

      await openAndSubmit(tester, 'secret');

      verify(
        () =>
            apiClient.post('/auth/recovery-code', body: {'password': 'secret'}),
      ).called(1);
      expect(find.text(_newCode), findsOneWidget);
      expect(frameWidth(tester), 480);
      expect(
        find.text(
          'Notez ce code et gardez-le en lieu sûr : il ne sera plus affiché.',
        ),
        findsOneWidget,
      );
      expect(find.text('Copier'), findsOneWidget);
      expect(find.text('Enregistrer dans un fichier'), findsOneWidget);
      // One way out: no cancel, a single « Terminé ».
      expect(find.byKey(const Key('recoveryModalCancel')), findsNothing);

      await tester.tap(find.byKey(const Key('recoveryModalDone')));
      await tester.pumpAndSettle();
      expect(find.text(_newCode), findsNothing);
    });

    testWidgets('« Enregistrer dans un fichier » writes the code', (
      tester,
    ) async {
      answerCode();
      await openAndSubmit(tester, 'secret');

      await tester.tap(find.byKey(const Key('recoveryCodeSaveButton')));
      await tester.pumpAndSettle();

      expect(files.saved, [
        ('code-de-recuperation-bastide.txt', '$_newCode\n'),
      ]);
      expect(find.text('Enregistré'), findsOneWidget);
      expect(find.text(_newCode), findsOneWidget);
    });
  });
}
