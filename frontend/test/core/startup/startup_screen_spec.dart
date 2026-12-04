import 'package:bastide/app.dart';
import 'package:bastide/core/backend/backend_connection.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/l10n/locale_provider.dart';
import 'package:bastide/core/theme/theme_mode_provider.dart';
import 'package:bastide/core/widgets/brand_mark.dart';
import 'package:bastide/core/widgets/tomettes.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_api.dart';
import '../../support/fake_backend.dart';

class _EnLocale extends LocaleController {
  @override
  Locale build() => const Locale('en');
}

void main() {
  late ScriptedBackendController backend;
  late int logsOpened;

  Future<void> pumpApp(
    WidgetTester tester, {
    BackendFailure? failure,
    bool english = false,
    ThemeMode? themeMode,
  }) async {
    backend = ScriptedBackendController(failure: failure);
    logsOpened = 0;
    await tester.pumpWidget(
      ProviderScope(
        // A fresh scope per pump: a test may pump fr, then en.
        key: UniqueKey(),
        overrides: [
          backendControllerProvider.overrideWith(() => backend),
          openLogsFolderProvider.overrideWithValue(() async => logsOpened++),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
          if (english) localeProvider.overrideWith(_EnLocale.new),
          if (themeMode != null) themeModeProvider.overrideWithValue(themeMode),
        ],
        child: const BastideApp(),
      ),
    );
    // One frame for the failed future to settle, one to render it.
    await tester.pump();
    await tester.pump();
  }

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('shows a splash while the backend starts', (tester) async {
    await pumpApp(tester);

    expect(find.byKey(const Key('startupLoading')), findsOneWidget);
    expect(find.text('Démarrage du moteur local…'), findsOneWidget);
    expect(
      find.text('Vos données restent sur cet ordinateur.'),
      findsOneWidget,
    );
    expect(find.byType(BrandMark), findsOneWidget);
    expect(tester.getSize(find.byType(BrandMark)), const Size.square(64));
    expect(find.byType(Tomettes), findsOneWidget);
    expect(find.byKey(const Key('startupRetry')), findsNothing);
  });

  testWidgets('the app proper appears once the backend is ready', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendControllerProvider.overrideWith(ReadyBackendController.new),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('startupLoading')), findsNothing);
    expect(find.byKey(const Key('authPrivacyLine')), findsOneWidget);
  });

  testWidgets('debug: carrying on past a version mismatch opens the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendControllerProvider.overrideWith(
            () => ReadyBackendController(
              readyConnection.withMismatchedAppVersion('0.2.0'),
            ),
          ),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('authPrivacyLine')), findsNothing);

    await tester.tap(find.byKey(const Key('startupContinueAnyway')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('startupContinueAnyway')), findsNothing);
    expect(find.byKey(const Key('authPrivacyLine')), findsOneWidget);
  });

  testWidgets('the schema message reassures that nothing changed', (
    tester,
  ) async {
    await pumpApp(
      tester,
      failure: const BackendFailure(BackendFailureKind.schemaTooNew),
      english: true,
    );

    expect(
      textOf(tester, 'startupFailureMessage'),
      contains('nothing has been changed'),
    );
  });

  testWidgets('release: a version mismatch names both versions', (
    tester,
  ) async {
    await pumpApp(
      tester,
      failure: const BackendFailure(
        BackendFailureKind.versionMismatch,
        appVersion: '0.2.0',
        backendVersion: '0.1.0',
      ),
      english: true,
    );

    expect(textOf(tester, 'startupFailureTitle'), 'Mismatched versions');
    expect(textOf(tester, 'startupFailureMessage'), contains('(0.2.0)'));
    expect(textOf(tester, 'startupFailureMessage'), contains('(0.1.0)'));
    expect(find.byKey(const Key('startupContinueAnyway')), findsNothing);
  });
}
