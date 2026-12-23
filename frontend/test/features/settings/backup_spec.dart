import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/storage/ui_preferences.dart';
import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/application/backup_controller.dart';
import 'package:bastide/features/settings/presentation/backup_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_api.dart';
import '../../support/categories_fixtures.dart';
import '../../support/dashboard_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/fake_backend.dart';
import '../../support/fake_ui_preferences.dart';
import '../../support/desktop_surface.dart';
import '../../support/pump_panel.dart';
import '../../support/rules_api.dart';
import '../../support/rules_fixtures.dart';

/// Stands in for the platform file dialogs.
class FakeBackupFiles implements BackupFiles {
  String? savePath = 'C:/sauvegardes/bastide';
  ({String name, Uint8List bytes})? picked;
  final written = <String, Uint8List>{};
  Object? writeError;

  /// The file type each dialog named.
  final typeLabels = <String>[];

  @override
  Future<String?> chooseSaveLocation(
    String suggestedName, {
    required String typeLabel,
  }) async {
    typeLabels.add(typeLabel);
    return savePath;
  }

  @override
  Future<void> write(String path, Uint8List bytes) async {
    if (writeError != null) throw writeError!;
    written[path] = bytes;
  }

  @override
  Future<({String name, Uint8List bytes})?> pick({
    required String typeLabel,
  }) async {
    typeLabels.add(typeLabel);
    return picked;
  }
}

final _exportedAt = DateTime.utc(2026, 9, 11, 12, 32);

Map<String, dynamic> _countsJson({
  int transactions = 1284,
  int accounts = 4,
  int rules = 30,
}) => {
  'accounts': accounts,
  'transactions': transactions,
  'categories': 12,
  'rules': rules,
  'recurring': 5,
  'goals': 2,
  'mortgages': 1,
  'properties': 1,
  'simulations': 3,
};

Map<String, dynamic> _summaryJson({
  int transactions = 1284,
  int accounts = 4,
}) => {
  'format_version': 1,
  'app_version': '0.1.0',
  'exported_at': _exportedAt.toIso8601String(),
  'currency': 'EUR',
  'last_import_at': '2026-09-04T08:00:00Z',
  'counts': _countsJson(transactions: transactions, accounts: accounts),
};

/// The data as it stands: one more import since the backup, on 18 September.
Map<String, dynamic> _currentJson({
  String? lastImportAt = '2026-09-18T08:00:00Z',
}) => {
  'app_version': '0.2.0',
  'last_import_at': lastImportAt,
  'counts': _countsJson(transactions: 1342, rules: 31),
};

Map<String, dynamic> _settingsJson({String? lastBackupAt}) => {
  'ai_enabled': false,
  'inference_base_url': 'http://127.0.0.1:11434/v1',
  'model_tag': null,
  'confidence_threshold': 0.8,
  'savings_rate_goal_percent': 20,
  'last_backup_at': lastBackupAt,
};

final _archive = Uint8List.fromList([80, 75, 3, 4]);

void main() {
  late FakeApi api;
  late FakeBackupFiles files;

  setUp(() {
    api = FakeApi();
    files = FakeBackupFiles();
    api.reply('GET', '/settings', _settingsJson());
    api.reply('GET', '/database/summary', _currentJson());
  });

  void stubUpload(String path, {Object? throws}) => api.on(
    'POST',
    path,
    (_) => throws == null ? _summaryJson() : throw throws,
  );

  ApiFailure failure(String code) => ApiFailure(code: code, message: code);

  group('card', () {
    Widget wrap({Locale locale = const Locale('fr')}) => panelApp(
      const Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(width: 900, child: BackupGroup()),
        ),
      ),
      api: api,
      locale: locale,
      overrides: [backupFilesProvider.overrideWithValue(files)],
    );

    testWidgets('⑥ then ⑦: preparing caption, then the toast with counts', (
      tester,
    ) async {
      useDesktopSurface(tester);
      final pending = Completer<ApiBytesResponse>();
      api.on('POST', '/backup/export', (_) => pending.future);
      api.reply('POST', '/backup/exported');

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsBackupExportButton')));
      await tester.pump();

      expect(find.text("Préparation de l’archive…"), findsOneWidget);

      pending.complete(
        ApiBytesResponse(
          bytes: _archive,
          headers: {'x-backup-summary': jsonEncode(_summaryJson())},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Sauvegarde enregistrée · 1'), findsOneWidget);
      expect(find.textContaining('opérations, 4 comptes.'), findsOneWidget);
      expect(find.textContaining('Dernière sauvegarde le'), findsOneWidget);
      expect(api.lastBody('POST', '/backup/exported'), {
        'exported_at': _exportedAt.toIso8601String(),
      });
      expect(files.typeLabels, ['Sauvegarde Bastide']);
      // Let the toast's timer run out so no timer outlives the test.
      await tester.pump(const Duration(seconds: 7));
    });

    testWidgets('a file that fails to write records no backup', (tester) async {
      useDesktopSurface(tester);
      files.writeError = const FileSystemException('read-only drive');
      api.on(
        'POST',
        '/backup/export',
        (_) => ApiBytesResponse(
          bytes: _archive,
          headers: {'x-backup-summary': jsonEncode(_summaryJson())},
        ),
      );

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsBackupExportButton')));
      await tester.pumpAndSettle();

      expect(find.text('L’export a échoué. Réessayez.'), findsOneWidget);
      expect(find.textContaining('Dernière sauvegarde le'), findsNothing);
      expect(api.callsTo('POST', '/backup/exported'), isEmpty);
      await tester.pump(const Duration(seconds: 7));
    });

    testWidgets('⑨ a newer-version file shows the refusal in the card', (
      tester,
    ) async {
      useDesktopSurface(tester);
      files.picked = (name: 'future.bastide', bytes: _archive);
      stubUpload('/backup/inspect', throws: failure('BACKUP_TOO_NEW'));

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsBackupRestoreButton')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settingsBackupRestoreError')),
        findsOneWidget,
      );
      expect(find.textContaining('Restauration impossible.'), findsOneWidget);
      expect(find.textContaining('version plus récente'), findsOneWidget);
      expect(find.byKey(const Key('backupConfirmSummary')), findsNothing);
    });

    testWidgets('⑧ confirms with the file summary, then restores', (
      tester,
    ) async {
      useDesktopSurface(tester);
      files.picked = (name: 'bastide-2026-09-11.bastide', bytes: _archive);
      stubUpload('/backup/inspect');
      stubUpload('/backup/restore');

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsBackupRestoreButton')));
      await tester.pumpAndSettle();

      expect(find.text('Restaurer cette sauvegarde ?'), findsOneWidget);
      expect(files.typeLabels, ['Sauvegarde Bastide']);
      expect(
        find.text(
          'Les données exportées le 11\u00a0septembre 2026 remplacent toutes vos '
          'données actuelles.',
        ),
        findsOneWidget,
      );
      expect(find.text('bastide-2026-09-11.bastide'), findsOneWidget);
      // No banner any more: the stake is the lead, the comparison the body.
      expect(find.byType(InlineBanner), findsNothing);
      expect(api.callsTo('POST', '/backup/restore'), isEmpty);

      await tester.tap(find.byKey(const Key('backupConfirmReplace')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('backupConfirmSummary')), findsNothing);
      expect(find.text('Sauvegarde restaurée'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
    });

    testWidgets('a refused restore keeps the modal open with the reason', (
      tester,
    ) async {
      useDesktopSurface(tester);
      files.picked = (name: 'x.bastide', bytes: _archive);
      stubUpload('/backup/inspect');
      stubUpload('/backup/restore', throws: failure('BACKUP_RUN_ACTIVE'));

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsBackupRestoreButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('backupConfirmReplace')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('appModalSaveError')), findsOneWidget);
      expect(
        find.textContaining('import de pack de règles est en cours'),
        findsOneWidget,
      );
    });

    Future<void> openModal(
      WidgetTester tester, {
      Locale locale = const Locale('fr'),
    }) async {
      useDesktopSurface(tester);
      files.picked = (name: 'bastide-2026-09-11.bastide', bytes: _archive);
      stubUpload('/backup/inspect');
      await tester.pumpWidget(wrap(locale: locale));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsBackupRestoreButton')));
      await tester.pumpAndSettle();
    }

    testWidgets('the modal renders in English', (tester) async {
      await openModal(tester, locale: const Locale('en'));

      expect(find.text('Restore this backup?'), findsOneWidget);
      expect(
        find.text(
          'The data exported on September\u00a011, 2026 replaces all your current '
          'data.',
        ),
        findsOneWidget,
      );
      expect(find.text('Current'), findsOneWidget);
      expect(find.text('Latest import'), findsOneWidget);
      expect(find.text('Export first'), findsOneWidget);
      expect(
        find.text(
          'This backup predates your latest import on September\u00a018, 2026.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('renders in English', (tester) async {
      useDesktopSurface(tester);
      await tester.pumpWidget(wrap(locale: const Locale('en')));
      await tester.pumpAndSettle();

      expect(find.text('Backup'), findsOneWidget);
      expect(find.text('No backup.'), findsOneWidget);
      expect(find.text('Import a file'), findsOneWidget);
    });
  });

  group('the whole app', () {
    /// Signs in, opens [panel] once, then restores a backup from Settings;
    /// [serveRestored] swaps in what the backend answers from then on.
    Future<void> openThenRestore(
      WidgetTester tester, {
      required String panel,
      required void Function() serveRestored,
    }) async {
      useDesktopSurface(tester);
      files.picked = (name: 'bastide-2026-09-11.bastide', bytes: _archive);
      stubUpload('/backup/inspect');
      stubUpload('/backup/restore');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendControllerProvider.overrideWith(ReadyBackendController.new),
            apiClientProvider.overrideWithValue(api),
            tokenStoreProvider.overrideWithValue(
              MemoryTokenStore()..token = 'tok-1',
            ),
            uiPreferencesStoreProvider.overrideWithValue(
              FakeUiPreferencesStore(),
            ),
            backupFilesProvider.overrideWithValue(files),
          ],
          child: const BastideApp(),
        ),
      );
      await tester.pumpAndSettle();

      for (final key in [
        'nav/$panel',
        'nav/settings',
        'settingsSection-data',
        'settingsBackupRestoreButton',
      ]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
      }
      serveRestored();
      await tester.tap(find.byKey(const Key('backupConfirmReplace')));
      await tester.pumpAndSettle();
      // Let the toast's timer run out.
      await tester.pump(const Duration(seconds: 7));
    }

    setUp(() {
      serveSignedInApp(
        api,
        const AuthUser(
          id: 'u1',
          email: 'ada@example.com',
          displayName: 'Ada',
          locale: 'fr',
          currency: 'EUR',
        ),
      );
      api.reply('GET', '/dashboard/month', dashboardMonthJson(hasData: true));
      RulesApi(
        api,
        categories: [testCategory(id: 'c1', name: 'Voilier')],
      );
    });

    testWidgets('after a restore, the dashboard opens on the restored data', (
      tester,
    ) async {
      await openThenRestore(
        tester,
        panel: 'dashboard',
        serveRestored: () => api.reply(
          'GET',
          '/dashboard/month',
          dashboardMonthJson(month: '2026-03', hasData: true),
        ),
      );
      await tester.tap(find.byKey(const Key('nav/dashboard')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Mars 2026'), findsOneWidget);
      expect(api.callsTo('GET', '/dashboard/habits').last.query, {
        'month': '2026-03',
      });
    });

    testWidgets('after a restore, Catégories opens on the restored data', (
      tester,
    ) async {
      await openThenRestore(
        tester,
        panel: 'categories',
        serveRestored: () => RulesApi(
          api,
          categories: [testCategory(id: 'c2', name: 'Jardin')],
          rules: [testRule(id: 'r2', categoryId: 'c2')],
        ),
      );
      await tester.tap(find.byKey(const Key('nav/categories')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('categoryTreeItem-c2')), findsOneWidget);
      expect(find.byKey(const Key('categoryTreeItem-c1')), findsNothing);
      expect(find.byKey(const Key('ruleRow-r2')), findsOneWidget);
    });
  });
}
