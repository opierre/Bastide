import 'package:bastide/features/settings/presentation/update_check_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/pump_panel.dart';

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
  late FakeApi api;

  setUp(() => api = FakeApi());

  void stubStatus(Map<String, dynamic> json) {
    api.reply('GET', '/settings/updates', json);
  }

  void stubCheck(Map<String, dynamic> json) {
    api.reply('POST', '/settings/updates/check', json);
  }

  group('card', () {
    Widget wrap({Locale locale = const Locale('fr')}) => panelApp(
      const Scaffold(body: UpdateCheckRow()),
      api: api,
      locale: locale,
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

      expect(api.callsTo('POST', '/settings/updates/check'), hasLength(1));
      expect(api.callsTo('GET', '/settings/updates'), hasLength(1));
      expect(find.text('Bastide 0.2.0 est disponible'), findsOneWidget);
      expect(find.byKey(const Key('appToast')), findsOneWidget);
      expect(
        find.text('Nouvelle version disponible : Bastide 0.2.0'),
        findsOneWidget,
      );
    });
  });
}
