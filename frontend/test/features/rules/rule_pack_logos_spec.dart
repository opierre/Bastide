import 'dart:convert';

import 'package:bastide/core/runs/run_progress_client.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/rules/application/rule_packs_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/rules_api.dart';
import '../../support/pack_import_runs.dart';
import '../../support/pump_panel.dart';

class FakeRulePackFiles implements RulePackFiles {
  FakeRulePackFiles({this.pickedSource});

  final String? pickedSource;
  final saved = <String>[];

  @override
  Future<String?> pick({required String typeLabel}) async {
    pickedLabels.add(typeLabel);
    return pickedSource;
  }

  /// The file type each open dialog named.
  final pickedLabels = <String>[];

  @override
  Future<String?> save({
    required String suggestedName,
    required String contents,
  }) async {
    saved.add(contents);
    return 'C:/packs/rules.json';
  }
}

/// A 1×1 transparent PNG — an invented picture, not anyone's logo.
const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

const _linkedLogo = {
  'url': 'https://upload.wikimedia.org/wikipedia/commons/a/ab/Example.svg',
  'license': 'CC0',
  'source': 'https://commons.wikimedia.org/wiki/File:Example.svg',
};

String _packSource({required bool withLogos}) => jsonEncode({
  'format_version': 1,
  'name': 'Commerces du quartier',
  'rules': [
    {
      'field': 'merchant',
      'type': 'contains',
      'pattern': 'CAFE DU PORT',
      'category_key': 'category.food.restaurants',
      if (withLogos) 'logo': {'data': _pngBase64},
    },
    {
      'field': 'merchant',
      'type': 'contains',
      'pattern': 'LIBRAIRIE DES QUAIS',
      'category_key': 'category.leisure.books',
      if (withLogos) 'logo': _linkedLogo,
    },
    {
      'field': 'merchant',
      'type': 'contains',
      'pattern': 'BOULANGERIE MARCEL',
      'category_key': 'category.food.groceries',
    },
  ],
});

Map<String, dynamic> _previewJson({required bool withLogos}) => {
  'name': 'Commerces du quartier',
  'total': 3,
  'new_count': 3,
  'duplicate_count': 0,
  'unresolved': <String>[],
  'would_match_count': 17,
  'samples': <Map<String, dynamic>>[],
  'logo_count': withLogos ? 2 : 0,
  'logo_download_count': withLogos ? 1 : 0,
};

Map<String, dynamic> _importJson({
  List<Map<String, dynamic>> failures = const [],
}) => {
  'created_count': 3,
  'skipped_count': 0,
  'unresolved': <String>[],
  'recategorized_count': 17,
  'logo_count': 1,
  'logo_skipped_count': 0,
  'logo_failures': failures,
};

Map<String, dynamic> _exportJson({
  bool withLogo = false,
  bool tooLarge = false,
}) => {
  'pack': {
    'format_version': 1,
    'name': 'Bastide rules',
    'rules': [
      {
        'field': 'merchant',
        'type': 'contains',
        'pattern': 'CAFE DU PORT',
        'category_key': 'category.food.restaurants',
        'enabled': true,
        if (withLogo) 'logo': {'data': _pngBase64},
      },
    ],
  },
  'omitted': <Map<String, dynamic>>[],
  'logo_count': withLogo ? 1 : 0,
  'logo_bytes': withLogo || tooLarge ? 68 : 0,
  'logos_too_large': tooLarge,
};

Widget _wrap(
  FakeApi api, {
  required FakeRulePackFiles files,
  required Locale locale,
  RunProgressClient? progress,
}) {
  RulesApi(api);
  return panelApp(
    const Scaffold(body: CategoriesScreen()),
    api: api,
    locale: locale,
    overrides: [
      runProgressClientProvider.overrideWithValue(
        progress ?? MockRunProgressClient(),
      ),
      rulePackFilesProvider.overrideWithValue(files),
    ],
  );
}

Future<void> _tapPackAction(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  late FakeApi api;

  setUp(() {
    api = FakeApi();
    api.reply('GET', '/rules/packs/builtin', <Map<String, dynamic>>[]);
  });

  for (final locale in const [Locale('fr'), Locale('en')]) {
    final l10n = lookupAppLocalizations(locale);

    group('${locale.languageCode}:', () {
      Future<Map<String, dynamic>> importThroughSheet(
        WidgetTester tester, {
        required bool tickDownload,
        List<Map<String, dynamic>> failures = const [],
      }) async {
        api.reply(
          'POST',
          '/rules/packs/preview',
          _previewJson(withLogos: true),
        );
        final progress = stubQuickPackImport(
          api,
          result: _importJson(failures: failures),
        );

        final files = FakeRulePackFiles(
          pickedSource: _packSource(withLogos: true),
        );
        await tester.pumpWidget(
          _wrap(api, files: files, locale: locale, progress: progress),
        );
        await tester.pumpAndSettle();
        await _tapPackAction(tester, 'rulePackImportButton');

        if (tickDownload) {
          final checkbox = find.byKey(const Key('rulePackDownloadLogos'));
          await tester.ensureVisible(checkbox);
          await tester.tap(checkbox);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const Key('rulePackImportConfirm')));
        await tester.pumpAndSettle();

        return api.callsTo('POST', '/rules/packs/import-runs').single.json;
      }

      testWidgets('ticking the box asks the import to download the logos', (
        tester,
      ) async {
        final body = await importThroughSheet(tester, tickDownload: true);
        expect(body['download_logos'], isTrue);
      });

      testWidgets('failed logos are listed after a successful import', (
        tester,
      ) async {
        await importThroughSheet(
          tester,
          tickDownload: true,
          failures: [
            {
              'index': 1,
              'pattern': 'LIBRAIRIE DES QUAIS',
              'reason': 'download_failed',
            },
            {'index': 0, 'pattern': 'CAFE DU PORT', 'reason': 'invalid_image'},
          ],
        );

        // Still reported as an import that worked.
        expect(find.text(l10n.rulePackImportedTitle(3)), findsOneWidget);
        expect(find.text(l10n.rulePackLogoFailuresTitle(2)), findsOneWidget);
        expect(
          find.byKey(const Key('rulePackLogoFailuresNotice')),
          findsOneWidget,
        );
        expect(
          find.text(
            l10n.rulePackLogoFailureDownloadFailed('LIBRAIRIE DES QUAIS'),
          ),
          findsOneWidget,
        );
        expect(
          find.text(l10n.rulePackLogoFailureInvalidImage('CAFE DU PORT')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('rulePackLogoFailuresClose')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.rulePackLogoFailuresTitle(2)), findsNothing);
      });

      Future<List<Map<String, String>>> exportWithLogos(
        WidgetTester tester, {
        required bool tooLarge,
        FakeRulePackFiles? files,
      }) async {
        api.on('GET', '/rules/packs/export', (call) {
          final withLogos = call.query?['include_logos'] == 'true';
          return _exportJson(
            withLogo: withLogos && !tooLarge,
            tooLarge: withLogos && tooLarge,
          );
        });

        await tester.pumpWidget(
          _wrap(api, files: files ?? FakeRulePackFiles(), locale: locale),
        );
        await tester.pumpAndSettle();
        await _tapPackAction(tester, 'rulePackExportButton');

        expect(find.text(l10n.rulePackExportIncludeLogos), findsOneWidget);
        await tester.tap(find.byKey(const Key('rulePackExportIncludeLogos')));
        await tester.pumpAndSettle();

        return [
          for (final call in api.callsTo('GET', '/rules/packs/export'))
            call.query!,
        ];
      }

      testWidgets('the export option re-asks for the pack with its logos', (
        tester,
      ) async {
        final files = FakeRulePackFiles();
        final queries = await exportWithLogos(
          tester,
          tooLarge: false,
          files: files,
        );

        expect(queries.map((query) => query['include_logos']), [
          'false',
          'true',
        ]);
        expect(find.text(l10n.rulePackExportLogoCount(1)), findsOneWidget);
        expect(
          find.byKey(const Key('rulePackExportLogosTooLarge')),
          findsNothing,
        );
        // The preview shows a stand-in for the picture, never its base64...
        final preview = find.byKey(const Key('rulePackExportPreview'));
        expect(
          find.descendant(
            of: preview,
            matching: find.textContaining(l10n.rulePackExportLogoElided(1)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: preview,
            matching: find.textContaining(_pngBase64),
          ),
          findsNothing,
        );

        // ...while the saved file carries it.
        await tester.tap(find.byKey(const Key('rulePackExportSave')));
        await tester.pumpAndSettle();
        expect(files.saved.single, contains(_pngBase64));
      });
    });
  }
}
