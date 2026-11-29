import 'dart:convert';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/runs/run_progress_client.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/rules/application/rule_packs_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/rules_api.dart';
import '../../support/transactions_api.dart' show categoryJson;
import '../../support/pack_import_runs.dart';

class MockApiClient extends Mock implements ApiClient {}

class FakeRulePackFiles implements RulePackFiles {
  FakeRulePackFiles({this.pickedSource});

  final String? pickedSource;
  final saved = <String>[];

  @override
  Future<String?> pick() async => pickedSource;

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
  MockApiClient apiClient, {
  required FakeRulePackFiles files,
  required Locale locale,
  RunProgressClient? progress,
}) {
  when(
    () => apiClient.get('/rules'),
  ).thenAnswer((_) async => [for (final rule in <Rule>[]) ruleJson(rule)]);
  when(() => apiClient.get('/categories')).thenAnswer(
    (_) async => [
      for (final category in <AppCategory>[]) categoryJson(category),
    ],
  );
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(apiClient),
      runProgressClientProvider.overrideWithValue(
        progress ?? MockRunProgressClient(),
      ),
      rulePackFilesProvider.overrideWithValue(files),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: CategoriesScreen()),
    ),
  );
}

Future<void> _tapPackAction(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  late MockApiClient apiClient;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    apiClient = MockApiClient();
    when(
      () => apiClient.get('/rules/packs/builtin'),
    ).thenAnswer((_) async => <Map<String, dynamic>>[]);
  });

  for (final locale in const [Locale('fr'), Locale('en')]) {
    final l10n = lookupAppLocalizations(locale);

    group('${locale.languageCode}:', () {
      Future<Map<String, dynamic>> importThroughSheet(
        WidgetTester tester, {
        required bool tickDownload,
        List<Map<String, dynamic>> failures = const [],
      }) async {
        when(
          () =>
              apiClient.post('/rules/packs/preview', body: any(named: 'body')),
        ).thenAnswer((_) async => _previewJson(withLogos: true));
        final progress = stubQuickPackImport(
          apiClient,
          result: _importJson(failures: failures),
        );

        final files = FakeRulePackFiles(
          pickedSource: _packSource(withLogos: true),
        );
        await tester.pumpWidget(
          _wrap(apiClient, files: files, locale: locale, progress: progress),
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

        return verify(
              () => apiClient.post(
                '/rules/packs/import-runs',
                body: captureAny(named: 'body'),
              ),
            ).captured.single
            as Map<String, dynamic>;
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
        when(
          () =>
              apiClient.get('/rules/packs/export', query: any(named: 'query')),
        ).thenAnswer((invocation) async {
          final query =
              invocation.namedArguments[#query] as Map<String, String>;
          final withLogos = query['include_logos'] == 'true';
          return _exportJson(
            withLogo: withLogos && !tooLarge,
            tooLarge: withLogos && tooLarge,
          );
        });

        await tester.pumpWidget(
          _wrap(apiClient, files: files ?? FakeRulePackFiles(), locale: locale),
        );
        await tester.pumpAndSettle();
        await _tapPackAction(tester, 'rulePackExportButton');

        expect(find.text(l10n.rulePackExportIncludeLogos), findsOneWidget);
        await tester.tap(find.byKey(const Key('rulePackExportIncludeLogos')));
        await tester.pumpAndSettle();

        return verify(
          () => apiClient.get(
            '/rules/packs/export',
            query: captureAny(named: 'query'),
          ),
        ).captured.cast<Map<String, String>>();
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
