import 'dart:typed_data';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/features/auth/application/current_user_provider.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/application/backup_controller.dart';
import 'package:bastide/features/settings/presentation/reset_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/pump_panel.dart';

/// Stands in for the save dialog of « Exporter d’abord ».
class FakeBackupFiles implements BackupFiles {
  final written = <String, Uint8List>{};

  @override
  Future<String?> chooseSaveLocation(
    String suggestedName, {
    required String typeLabel,
  }) async => 'C:/sauvegardes/bastide';

  @override
  Future<void> write(String path, Uint8List bytes) async =>
      written[path] = bytes;

  @override
  Future<({String name, Uint8List bytes})?> pick({
    required String typeLabel,
  }) async => null;
}

Map<String, dynamic> _summaryJson({int transactions = 1284}) => {
  'counts': {
    'accounts': 4,
    'transactions': transactions,
    'categories': 12,
    'rules': 30,
    'recurring': 5,
    'goals': 2,
    'mortgages': 1,
    'properties': 1,
    'simulations': 3,
  },
};

const _user = AuthUser(
  id: 'u1',
  email: 'camille@example.com',
  displayName: 'Camille Dubois',
  locale: 'fr',
  currency: 'EUR',
);

void main() {
  late FakeApi api;
  late FakeBackupFiles files;

  setUp(() {
    api = FakeApi();
    files = FakeBackupFiles();
    api.reply('GET', '/settings', {
      'ai_enabled': false,
      'inference_base_url': 'http://127.0.0.1:11434/v1',
      'model_tag': null,
      'confidence_threshold': 0.8,
      'savings_rate_goal_percent': 20,
      'last_backup_at': null,
    });
    api.reply('GET', '/database/summary', _summaryJson());
  });

  void stubReset({Object? throws}) => api.on(
    'POST',
    '/database/reset',
    (_) => throws == null ? _summaryJson() : throw throws,
  );

  Widget wrap({Locale locale = const Locale('fr')}) => panelApp(
    const Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(width: 900, child: ResetGroup()),
      ),
    ),
    api: api,
    locale: locale,
    overrides: [
      currentUserProvider.overrideWithValue(_user),
      backupFilesProvider.overrideWithValue(files),
    ],
  );

  Future<void> openModal(WidgetTester tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settingsResetButton')));
    await tester.pumpAndSettle();
  }

  group('card', () {
    testWidgets('the delete waits for the word, in any case', (tester) async {
      useDesktopSurface(tester);
      stubReset();
      await openModal(tester);

      Future<void> type(String value) async {
        await tester.enterText(
          find.byKey(const Key('resetConfirmInput')),
          value,
        );
        await tester.pumpAndSettle();
      }

      expect(
        find.text('Saisissez « supprimer » pour confirmer'),
        findsOneWidget,
      );
      expect(
        find.text('Majuscules ou minuscules, peu importe.'),
        findsOneWidget,
      );
      expect(tester.widget<AppButton>(_submit).onPressed, isNull);

      await type('suppr');
      expect(tester.widget<AppButton>(_submit).onPressed, isNull);
      expect(api.callsTo('POST', '/database/reset'), isEmpty);

      for (final word in ['supprimer', 'SUPPRIMER', 'Supprimer']) {
        await type(word);
        expect(tester.widget<AppButton>(_submit).onPressed, isNotNull);
      }
    });

    testWidgets('⑪ confirming deletes, closes and says the catalog is back', (
      tester,
    ) async {
      useDesktopSurface(tester);
      stubReset();
      await openModal(tester);
      await tester.enterText(
        find.byKey(const Key('resetConfirmInput')),
        'SUPPRIMER',
      );
      await tester.pumpAndSettle();

      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(api.callsTo('POST', '/database/reset'), hasLength(1));
      expect(find.byKey(const Key('resetConfirmCounts')), findsNothing);
      expect(find.text('Base de données réinitialisée.'), findsOneWidget);
      // Let the toast's timer run out so no timer outlives the test.
      await tester.pump(const Duration(seconds: 7));
    });

    testWidgets('a refused reset closes the modal and reports it on the row', (
      tester,
    ) async {
      useDesktopSurface(tester);
      stubReset(
        throws: const ApiFailure(code: 'RESET_RUN_ACTIVE', message: 'busy'),
      );
      await openModal(tester);
      await tester.enterText(
        find.byKey(const Key('resetConfirmInput')),
        'SUPPRIMER',
      );
      await tester.pumpAndSettle();

      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('resetConfirmCounts')), findsNothing);
      expect(find.byKey(const Key('settingsResetError')), findsOneWidget);
      expect(
        find.textContaining('Réinitialisation impossible.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('import de pack de règles est en cours'),
        findsOneWidget,
      );
    });

    testWidgets('reopening the modal shows the counts as they are now', (
      tester,
    ) async {
      useDesktopSurface(tester);
      api.reply('GET', '/database/summary', _summaryJson(transactions: 40));
      await openModal(tester);
      expect(find.text('40'), findsOneWidget);

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      // An import lands while the modal is closed.
      api.reply('GET', '/database/summary', _summaryJson(transactions: 160));
      await tester.tap(find.byKey(const Key('settingsResetButton')));
      await tester.pumpAndSettle();

      expect(find.text('160'), findsOneWidget);
      expect(find.text('40'), findsNothing);
    });

    testWidgets('counts that fail to load say so and reload on retry', (
      tester,
    ) async {
      useDesktopSurface(tester);
      var fail = true;
      api.on(
        'GET',
        '/database/summary',
        (_) => fail
            ? throw const ApiFailure(code: 'INTERNAL', message: 'boom')
            : _summaryJson(transactions: 40),
      );
      await openModal(tester);

      expect(
        find.text('Impossible de lire ce que contient ce profil.'),
        findsOneWidget,
      );
      // The user cannot delete what they were not shown.
      await tester.enterText(
        find.byKey(const Key('resetConfirmInput')),
        'supprimer',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppButton>(_submit).onPressed, isNull);

      fail = false;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('modalLoadError')), findsNothing);
      expect(find.text('40'), findsOneWidget);
      expect(tester.widget<AppButton>(_submit).onPressed, isNotNull);
    });

    testWidgets('renders in English, with its own confirmation word', (
      tester,
    ) async {
      useDesktopSurface(tester);
      await tester.pumpWidget(wrap(locale: const Locale('en')));
      await tester.pumpAndSettle();

      expect(find.text('Reset the database'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settingsResetButton')));
      await tester.pumpAndSettle();

      expect(find.text('Reset the database?'), findsOneWidget);
      expect(find.text('Type “delete” to confirm'), findsOneWidget);
      expect(find.text('Upper or lower case, either works.'), findsOneWidget);
      expect(find.text('Export first'), findsOneWidget);
      expect(find.text('Delete everything'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('resetConfirmInput')),
        'DELETE',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppButton>(_submit).onPressed, isNotNull);
    });
  });
}

final _submit = find.byKey(const Key('resetConfirmSubmit'));
