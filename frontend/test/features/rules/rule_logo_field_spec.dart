import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/widgets/monogram_avatar.dart';
import 'package:bastide/features/rules/domain/rule.dart';
import 'package:bastide/features/rules/presentation/rule_editor_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/categories_fixtures.dart';
import '../../support/rules_api.dart';
import '../../support/pump_panel.dart';

// A 1×1 transparent PNG.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Map<String, dynamic> _ruleJson({bool logo = false}) => {
  'id': 'r1',
  'priority': 1,
  'match_field': 'description_clean',
  'match_type': 'contains',
  'pattern': 'STREAMFLIX',
  'category_id': 'leisure',
  'enabled': true,
  'logo_updated_at': logo ? '2026-05-14T10:00:00Z' : null,
  'created_at': '2026-01-01T00:00:00Z',
};

Widget _wrap(FakeApi api, {Rule? rule, Locale locale = const Locale('fr')}) {
  RulesApi(
    api,
    rules: [?rule],
    categories: [testCategory(id: 'leisure', name: 'category.leisure')],
  );
  return panelApp(
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showRuleEditor(context, initial: rule),
          child: const Text('open'),
        ),
      ),
    ),
    api: api,
    locale: locale,
  );
}

Future<void> _open(WidgetTester tester) async {
  // A desktop window: the editor is taller than the default test surface.
  tester.view.physicalSize = const Size(1440, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  late FakeApi api;

  setUp(() {
    api = FakeApi();
    api.reply('POST', '/rules/preview', {
      'match_count': 0,
      'samples': <dynamic>[],
    });
    api.reply(
      'GET',
      '/rules/r1/logo',
      ApiBytesResponse(bytes: _png, headers: {}),
    );
  });

  for (final (locale, choose) in [
    (const Locale('fr'), 'Choisir une image'),
    (const Locale('en'), 'Choose a picture'),
  ]) {
    testWidgets(
      'a saved rule offers to choose a logo (${locale.languageCode})',
      (tester) async {
        await tester.pumpWidget(
          _wrap(api, rule: Rule.fromJson(_ruleJson()), locale: locale),
        );
        await _open(tester);

        expect(find.text(choose), findsOneWidget);
        expect(find.byKey(const Key('ruleFormLogoRemove')), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('ruleFormLogoPreview')),
            matching: find.byType(MonogramAvatar),
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'a rule with a logo previews it, and removing it brings the monogram back',
    (tester) async {
      api.reply('DELETE', '/rules/r1/logo', _ruleJson());
      await tester.pumpWidget(
        _wrap(api, rule: Rule.fromJson(_ruleJson(logo: true))),
      );
      await _open(tester);

      expect(find.byKey(const Key('institutionAvatarLogo')), findsOneWidget);
      // Decoded at its display size, not the stored resolution.
      final logo = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const Key('institutionAvatarLogo')),
          matching: find.byType(Image),
        ),
      );
      expect(
        (logo.image as ResizeImage).height,
        (logo.height! * tester.view.devicePixelRatio).ceil(),
      );
      expect(find.text('Remplacer…'), findsOneWidget);
      // The remove action is the ghost « Retirer ».
      expect(
        find.descendant(
          of: find.byKey(const Key('ruleFormLogoRemove')),
          matching: find.text('Retirer'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('ruleFormLogoRemove')));
      await tester.pumpAndSettle();

      expect(api.callsTo('DELETE', '/rules/r1/logo'), hasLength(1));
      expect(find.byKey(const Key('institutionAvatarLogo')), findsNothing);
      expect(find.byKey(const Key('ruleFormLogoRemove')), findsNothing);
    },
  );
}
