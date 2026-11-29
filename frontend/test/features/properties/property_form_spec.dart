import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/features/properties/presentation/property_form_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/core/api/api_client_provider.dart';

import '../../support/fake_api.dart';
import '../../support/networth_api.dart';

import '../../support/properties_fixtures.dart';

Widget _wrap({
  required PropertiesApi properties,
  required Widget modal,
  Locale locale = const Locale('fr'),
}) {
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(properties.api)],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: modal),
    ),
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Finder _dateInput(String key) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.byType(EditableText),
);

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

/// The frame ③ worked example: the studio held at 50 %.
Future<void> _fillStudio(WidgetTester tester, {String ownership = '50'}) async {
  await tester.enterText(
    find.byKey(const Key('propertyFormLabel')),
    'Studio Villeurbanne',
  );
  await tester.enterText(find.byKey(const Key('propertyFormValue')), '145000');
  await tester.enterText(_dateInput('propertyFormValuedOn'), '05/03/2026');
  await tester.enterText(
    find.byKey(const Key('propertyFormOwnership')),
    ownership,
  );
  await tester.pump();
}

void main() {
  testWidgets('an empty submit explains each missing field and saves nothing', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = PropertiesApi(FakeApi(), properties: [testStudio()]);
    await tester.pumpWidget(
      _wrap(
        properties: controller,
        modal: const PropertyFormModal(currency: 'EUR'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('propertyFormOwnership')), '0');
    await tester.tap(find.byKey(const Key('propertyFormSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Donnez un nom à ce bien.'), findsOneWidget);
    expect(find.text('Saisissez un montant supérieur à zéro.'), findsOneWidget);
    expect(find.text('Date invalide (JJ/MM/AAAA).'), findsOneWidget);
    expect(
      find.text('Indiquez une quote-part entre 0,01 et 100\u00A0%.'),
      findsOneWidget,
    );
    expect(controller.created, isEmpty);
  });

  testWidgets(
    'the ownership label carries the held share live, and saves in bps',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = PropertiesApi(FakeApi(), properties: [testStudio()]);
      await tester.pumpWidget(
        _wrap(
          properties: controller,
          modal: const PropertyFormModal(currency: 'EUR'),
        ),
      );
      await tester.pumpAndSettle();

      // Opens at 100 %: no share to state until there is a value.
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('propertyFormOwnership')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        '100',
      );
      expect(find.byKey(const Key('propertyFormOwnershipShare')), findsNothing);

      await _fillStudio(tester);
      final share = formatAmount(
        amountMinor: 7250000,
        currency: 'EUR',
        locale: 'fr',
      );
      expect(_text(tester, 'propertyFormOwnershipShare'), 'part : $share');

      await tester.tap(find.byKey(const Key('propertyFormKind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Locatif').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('propertyFormSubmit')));
      await tester.pumpAndSettle();

      expect(controller.created.single, {
        'label': 'Studio Villeurbanne',
        'address': null,
        'kind': 'rental',
        'market_value_minor': 14500000,
        'valued_on': '2026-03-05',
        'ownership_bps': 5000,
      });
    },
  );

  testWidgets('editing prefills the address, and emptying it clears it', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = PropertiesApi(FakeApi(), properties: [testStudio()]);
    await tester.pumpWidget(
      _wrap(
        properties: controller,
        locale: const Locale('en'),
        modal: PropertyFormModal(
          currency: 'EUR',
          initial: testStudio(address: '8 allée des Tilleuls'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Address (optional)'), findsOneWidget);
    expect(find.text('8 allée des Tilleuls'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('propertyFormAddress')), ' ');
    await tester.tap(find.byKey(const Key('propertyFormSubmit')));
    await tester.pumpAndSettle();

    expect(controller.patched.single.$2['address'], isNull);
  });

  testWidgets('a valuation in the future is explained under its date', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = PropertiesApi(FakeApi())
      ..api.fail(
        'POST',
        '/properties',
        code: 'PROPERTY_VALUATION_IN_FUTURE',
        message: 'future',
      );
    await tester.pumpWidget(
      _wrap(
        properties: controller,
        modal: const PropertyFormModal(currency: 'EUR'),
      ),
    );
    await tester.pumpAndSettle();

    await _fillStudio(tester);
    await tester.tap(find.byKey(const Key('propertyFormSubmit')));
    await tester.pumpAndSettle();

    expect(
      find.text('Une date d’estimation ne peut pas être dans le futur.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('appModalSaveError')), findsNothing);
  });

  testWidgets('a new valuation sends the value with its date', (tester) async {
    _useDesktopSurface(tester);
    final controller = PropertiesApi(FakeApi(), properties: [testStudio()]);
    await tester.pumpWidget(
      _wrap(
        properties: controller,
        locale: const Locale('en'),
        modal: PropertyRevalueModal(property: testStudio()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New valuation'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('propertyRevalueValue')),
      '150000',
    );
    await tester.enterText(_dateInput('propertyRevalueValuedOn'), '5/2/2026');
    await tester.tap(find.byKey(const Key('propertyRevalueSubmit')));
    await tester.pumpAndSettle();

    expect(controller.patched.single.$1, 'p2');
    expect(controller.patched.single.$2, {
      'market_value_minor': 15000000,
      'valued_on': '2026-05-02',
    });
  });
}
