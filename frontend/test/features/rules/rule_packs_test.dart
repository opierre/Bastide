import 'dart:convert';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/runs/run_progress_client.dart';
import 'package:bastide/core/runs/run_progress_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/app_modal.dart';
import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/features/categories/application/categories_controller.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/categories/presentation/categories_screen.dart';
import 'package:bastide/features/rules/application/rule_packs_controller.dart';
import 'package:bastide/features/rules/application/rules_controller.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/fake_categories_controller.dart';
import '../../support/fake_rules_controller.dart';
import '../../support/pack_import_runs.dart';

class MockApiClient extends Mock implements ApiClient {}

/// A `RulePackFiles` double: hands back a canned document, and records what an
/// export would have written instead of touching the filesystem.
class FakeRulePackFiles implements RulePackFiles {
  FakeRulePackFiles({this.pickedSource, this.savePath = 'C:/packs/rules.json'});

  final String? pickedSource;
  final String? savePath;

  final saved = <({String name, String contents})>[];

  @override
  Future<String?> pick() async => pickedSource;

  @override
  Future<String?> save({
    required String suggestedName,
    required String contents,
  }) async {
    saved.add((name: suggestedName, contents: contents));
    return savePath;
  }
}

String _packSource({
  int formatVersion = 1,
  String type = 'contains',
  String name = 'Commerçants français',
}) => jsonEncode({
  'format_version': formatVersion,
  'name': name,
  'locale': 'fr',
  'rules': [
    {
      'field': 'merchant',
      'type': type,
      'pattern': 'CARREFOUR',
      'category_key': 'category.food.groceries',
    },
  ],
});

Map<String, dynamic> _builtinJson({bool imported = false}) => {
  'id': 'fr-starter',
  'name': 'Commerçants français',
  'locale': 'fr',
  'rule_count': 12,
  'imported': imported,
};

Map<String, dynamic> _previewJson({
  int total = 12,
  int newCount = 10,
  int duplicateCount = 2,
  List<String> unresolved = const [],
  int wouldMatch = 342,
}) => {
  'name': 'Commerçants français',
  'total': total,
  'new_count': newCount,
  'duplicate_count': duplicateCount,
  'unresolved': unresolved,
  'would_match_count': wouldMatch,
  'samples': [
    {
      'id': 't1',
      'description_clean': 'CB CARREFOUR PARIS 15',
      'booked_date': '2026-05-14',
    },
  ],
};

Map<String, dynamic> _exportJson({
  List<Map<String, dynamic>> omitted = const [],
}) => {
  'pack': {
    'format_version': 1,
    'name': 'Bastide rules',
    'locale': 'fr',
    'rules': [
      {
        'field': 'merchant',
        'type': 'contains',
        'pattern': 'VIR SALAIRE DUPONT',
        'category_key': 'category.income.salary',
        'enabled': true,
      },
    ],
  },
  'omitted': omitted,
};

Widget _wrap(
  MockApiClient apiClient, {
  required FakeRulePackFiles files,
  FakeRulesController? rules,
  RunProgressClient? progress,
  List<AppCategory> categories = const [],
}) {
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(apiClient),
      runProgressClientProvider.overrideWithValue(
        progress ?? MockRunProgressClient(),
      ),
      rulePackFilesProvider.overrideWithValue(files),
      rulesControllerProvider.overrideWith(
        () => rules ?? FakeRulesController(),
      ),
      categoriesControllerProvider.overrideWith(
        () => FakeCategoriesController(initialCategories: categories),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('fr'),
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: CategoriesScreen()),
    ),
  );
}

/// The rules pane stands beside the tree: nothing to open, only to settle.
Future<void> _openRules(WidgetTester tester) async {
  await tester.pumpAndSettle();
}

void main() {
  late MockApiClient apiClient;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    apiClient = MockApiClient();
    when(
      () => apiClient.get('/rules/packs/builtin'),
    ).thenAnswer((_) async => [_builtinJson()]);
  });

  testWidgets(
    'importing a file always shows the report before writing anything',
    (tester) async {
      when(
        () => apiClient.post('/rules/packs/preview', body: any(named: 'body')),
      ).thenAnswer((_) async => _previewJson());
      final progress = stubQuickPackImport(
        apiClient,
        result: {
          'created_count': 10,
          'skipped_count': 2,
          'unresolved': <String>[],
          'recategorized_count': 342,
        },
      );

      final files = FakeRulePackFiles(pickedSource: _packSource());
      await tester.pumpWidget(
        _wrap(
          apiClient,
          files: files,
          progress: progress,
          categories: [
            testCategory(id: 'food', name: 'category.food'),
            testCategory(
              id: 'groceries',
              parentId: 'food',
              name: 'category.food.groceries',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await _openRules(tester);

      await tester.tap(find.byKey(const Key('rulePackImportButton')));
      await tester.pumpAndSettle();

      // Nothing written yet — the report comes first, always.
      verifyNever(
        () => apiClient.post(
          '/rules/packs/import-runs',
          body: any(named: 'body'),
        ),
      );
      expect(
        find.text(
          'Ce pack catégoriserait 342 de vos transactions non catégorisées.',
        ),
        findsOneWidget,
      );
      expect(find.text('10'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      // Each rule on the table: its pattern, then the category its key names.
      final row = find.byKey(const Key('rulePackRule-0'));
      await tester.ensureVisible(row);
      expect(
        find.descendant(of: row, matching: find.text('CARREFOUR')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.textContaining('Alimentation')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('rulePackImportConfirm')));
      await tester.pumpAndSettle();

      verify(
        () => apiClient.post(
          '/rules/packs/import-runs',
          body: any(named: 'body'),
        ),
      ).called(1);
      expect(find.text('10 règles importées'), findsOneWidget);
    },
  );

  testWidgets('a refused pack explains why, and never reaches the backend', (
    tester,
  ) async {
    final files = FakeRulePackFiles(pickedSource: _packSource(type: 'regex'));
    await tester.pumpWidget(_wrap(apiClient, files: files));
    await tester.pumpAndSettle();
    await _openRules(tester);

    await tester.tap(find.byKey(const Key('rulePackImportButton')));
    await tester.pumpAndSettle();

    // An acknowledgement: the reason in a banner, one « Fermer ».
    final modal = tester.widget<AppModal>(
      find.byKey(const Key('rulePackRefusedModal')),
    );
    expect(modal.kind, AppModalKind.acknowledgement);
    expect(modal.actions, hasLength(1));
    expect(find.text('Ce fichier n’a pas été accepté'), findsOneWidget);
    expect(find.byKey(const Key('rulePackRefusal')), findsOneWidget);
    expect(find.textContaining('Rien n’a été importé.'), findsOneWidget);
    verifyNever(
      () => apiClient.post('/rules/packs/preview', body: any(named: 'body')),
    );

    await tester.tap(find.byKey(const Key('rulePackRefusedClose')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rulePackRefusedModal')), findsNothing);
  });

  testWidgets(
    'export shows the pack contents and the omission report before saving',
    (tester) async {
      when(
        () => apiClient.get('/rules/packs/export', query: any(named: 'query')),
      ).thenAnswer(
        (_) async => _exportJson(
          omitted: [
            {'rule_id': 'r9', 'pattern': '^CB .*AMAZON', 'reason': 'regex'},
          ],
        ),
      );

      final files = FakeRulePackFiles();
      await tester.pumpWidget(_wrap(apiClient, files: files));
      await tester.pumpAndSettle();
      await _openRules(tester);

      await tester.tap(find.byKey(const Key('rulePackExportButton')));
      await tester.pumpAndSettle();

      // The contents, verbatim — including the pattern that carries a name.
      expect(find.byKey(const Key('rulePackExportPreview')), findsOneWidget);
      // Scoped to the preview: the privacy notice quotes the same label as its
      // example, which is the point of the example but not what this asserts.
      expect(
        find.descendant(
          of: find.byKey(const Key('rulePackExportPreview')),
          matching: find.textContaining('VIR SALAIRE DUPONT'),
        ),
        findsOneWidget,
      );
      // The privacy warning is a banner to read, with nothing to click away.
      final notice = tester.widget<InlineBanner>(
        find.byKey(const Key('rulePackPrivacyNotice')),
      );
      expect(notice.tone, BannerTone.warning);
      expect(notice.onDismiss, isNull);
      expect(notice.actions, isEmpty);
      expect(find.byKey(const Key('rulePackOmitted-r9')), findsOneWidget);
      expect(files.saved, isEmpty);

      await tester.tap(find.byKey(const Key('rulePackExportSave')));
      await tester.pumpAndSettle();

      expect(files.saved, hasLength(1));
      expect(files.saved.single.name, 'Bastide-rules.json');
      expect(files.saved.single.contents, contains('VIR SALAIRE DUPONT'));
    },
  );

  group('pack action buttons', () {
    testWidgets('the built-in pack button previews that pack, no file', (
      tester,
    ) async {
      when(
        () => apiClient.post('/rules/packs/preview', body: any(named: 'body')),
      ).thenAnswer((_) async => _previewJson());

      await tester.pumpWidget(_wrap(apiClient, files: FakeRulePackFiles()));
      await tester.pumpAndSettle();
      await _openRules(tester);

      await tester.tap(find.byKey(const Key('rulePackImportBuiltinButton')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rulePackHeadline')), findsOneWidget);
      final body =
          verify(
                () => apiClient.post(
                  '/rules/packs/preview',
                  body: captureAny(named: 'body'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(body['builtin_id'], 'fr-starter');
    });

    testWidgets('importing the built-in pack hides its button', (tester) async {
      when(
        () => apiClient.post('/rules/packs/preview', body: any(named: 'body')),
      ).thenAnswer((_) async => _previewJson());
      final progress = stubQuickPackImport(
        apiClient,
        result: {
          'created_count': 10,
          'skipped_count': 2,
          'unresolved': <String>[],
          'recategorized_count': 0,
        },
      );
      var imported = false;
      when(
        () => apiClient.get('/rules/packs/builtin'),
      ).thenAnswer((_) async => [_builtinJson(imported: imported)]);

      await tester.pumpWidget(
        _wrap(apiClient, files: FakeRulePackFiles(), progress: progress),
      );
      await tester.pumpAndSettle();
      await _openRules(tester);
      await tester.tap(find.byKey(const Key('rulePackImportBuiltinButton')));
      await tester.pumpAndSettle();

      // The backend records the import with the rules: the next list says so.
      imported = true;
      await tester.tap(find.byKey(const Key('rulePackImportConfirm')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('rulePackImportBuiltinButton')),
        findsNothing,
      );
      expect(find.byKey(const Key('rulePackImportButton')), findsOneWidget);
    });
  });
}
