import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/settings/presentation/update_check_row.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/desktop_surface.dart';

class _MockApiClient extends Mock implements ApiClient {}

Map<String, dynamic> _status({
  bool enabled = true,
  String? latest,
  bool available = false,
  bool reachable = true,
}) => {
  'enabled': enabled,
  'current_version': '0.1.0',
  'latest_version': latest,
  'update_available': available,
  'release_url': available
      ? 'https://github.com/opierre/Bastide/releases/tag/v$latest'
      : null,
  'checked_at': latest == null ? null : '2026-10-11T09:00:00Z',
  'reachable': reachable,
};

void main() {
  late _MockApiClient apiClient;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() => apiClient = _MockApiClient());

  void stubStatus(Map<String, dynamic> json) {
    when(
      () => apiClient.get('/settings/updates'),
    ).thenAnswer((_) async => json);
  }

  void stubCheck(Map<String, dynamic> json) {
    when(
      () => apiClient.post('/settings/updates/check'),
    ).thenAnswer((_) async => json);
  }

  void stubPatch() {
    when(
      () => apiClient.patch('/settings', body: any(named: 'body')),
    ).thenAnswer(
      (_) async => {
        'ai_enabled': false,
        'inference_base_url': 'http://127.0.0.1:11434/v1',
        'model_tag': null,
        'confidence_threshold': 0.8,
        'savings_rate_goal_percent': 20,
        'update_check_enabled': true,
      },
    );
  }

  group('card', () {
    Widget wrap({Locale locale = const Locale('fr')}) => ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(apiClient)],
      child: MaterialApp(
        locale: locale,
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: UpdateCheckRow()),
      ),
    );

    testWidgets(
      'off: no status, no check button, only what turning it on would send',
      (tester) async {
        useDesktopSurface(tester);
        stubStatus(_status(enabled: false));

        await tester.pumpWidget(wrap());
        await tester.pumpAndSettle();

        expect(find.text('Mises à jour'), findsOneWidget);
        expect(find.byKey(const Key('settingsUpdateStatus')), findsNothing);
        expect(find.byKey(const Key('settingsUpdateAvailable')), findsNothing);
        expect(find.byKey(const Key('settingsUpdateCheckNow')), findsNothing);
        expect(
          find.textContaining('Rien d’autre n’est envoyé'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a newer release is offered with a download link', (
      tester,
    ) async {
      useDesktopSurface(tester);
      stubStatus(_status(latest: '0.2.0', available: true));

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.text('Bastide 0.2.0 est disponible'), findsOneWidget);
      expect(find.byKey(const Key('settingsUpdateCheckNow')), findsOneWidget);
      expect(find.byKey(const Key('settingsUpdateDownload')), findsOneWidget);
    });

    testWidgets('offline says GitHub could not be reached', (tester) async {
      useDesktopSurface(tester);
      stubStatus(_status(reachable: false));

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.text('GitHub n’a pas pu être joint.'), findsOneWidget);
    });

    testWidgets('tapping the toggle opts in', (tester) async {
      useDesktopSurface(tester);
      stubStatus(_status(enabled: false));
      stubPatch();

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      stubStatus(_status(latest: '0.2.0', available: true));
      await tester.tap(find.byKey(const Key('settingsUpdateToggle')));
      await tester.pumpAndSettle();

      verify(
        () =>
            apiClient.patch('/settings', body: {'update_check_enabled': true}),
      ).called(1);
      expect(find.byKey(const Key('settingsUpdateAvailable')), findsOneWidget);
    });

    testWidgets('« Vérifier maintenant » forces a check and shows it', (
      tester,
    ) async {
      useDesktopSurface(tester);
      stubStatus(_status(latest: '0.1.0'));

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      expect(find.text('Vous utilisez la dernière version.'), findsOneWidget);

      stubCheck(_status(latest: '0.2.0', available: true));
      await tester.tap(find.byKey(const Key('settingsUpdateCheckNow')));
      await tester.pumpAndSettle();

      verify(() => apiClient.post('/settings/updates/check')).called(1);
      verify(() => apiClient.get('/settings/updates')).called(1);
      expect(find.text('Bastide 0.2.0 est disponible'), findsOneWidget);
      expect(find.byKey(const Key('appToast')), findsOneWidget);
      expect(
        find.text('Nouvelle version disponible : Bastide 0.2.0'),
        findsOneWidget,
      );
    });

    testWidgets('a check the sidecar refuses ends on an error toast', (
      tester,
    ) async {
      useDesktopSurface(tester);
      stubStatus(_status(latest: '0.1.0'));
      when(
        () => apiClient.post('/settings/updates/check'),
      ).thenThrow(Exception('sidecar down'));

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsUpdateCheckNow')));
      await tester.pumpAndSettle();

      expect(find.text('La vérification a échoué'), findsOneWidget);
      expect(
        find.text('Bastide n’a pas pu lancer la vérification. Réessayez.'),
        findsOneWidget,
      );
    });
  });
}
