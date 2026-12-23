import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/pictures/pictures.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/accounts/presentation/accounts_screen.dart';
import 'package:bastide/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/accounts_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/fake_api.dart';
import '../../support/pump_panel.dart';

class _MockPictureFiles extends Mock implements PictureFiles {}

class _MockPictureImaging extends Mock implements PictureImaging {}

class _FakeImage extends Fake implements ui.Image {}

/// A 1 px PNG the engine can decode.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9'
  'awAAAABJRU5ErkJggg==',
);

Map<String, dynamic> _institution(
  String name, {
  List<String>? names,
  int accounts = 0,
  int placements = 0,
  int loans = 0,
  String? logoId,
}) => {
  'name': name,
  'names': names ?? [name],
  'account_count': accounts,
  'placement_count': placements,
  'loan_count': loans,
  'logo_id': logoId,
  'logo_updated_at': logoId == null ? null : '2026-05-14T10:00:00Z',
};

final _logo = find.byKey(const Key('institutionAvatarLogo'));

Finder _in(String key, Finder matching) =>
    find.descendant(of: find.byKey(Key(key)), matching: matching);

void main() {
  late FakeApi api;
  late _MockPictureFiles files;
  late _MockPictureImaging imaging;

  setUpAll(() {
    registerFallbackValue(_FakeImage());
    registerFallbackValue(Rect.zero);
    registerFallbackValue(Uint8List(0));
  });

  setUp(() {
    api = FakeApi();
    files = _MockPictureFiles();
    imaging = _MockPictureImaging();
    api.reply(
      'GET',
      '/institutions/logos/:id',
      ApiBytesResponse(bytes: _png, headers: const {}),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('fr'),
  }) async {
    useDesktopSurface(tester);
    api.reply('GET', '/settings', {
      'ai_enabled': false,
      'inference_base_url': 'http://127.0.0.1:11434/v1',
      'model_tag': null,
      'confidence_threshold': 0.8,
      'declared_monthly_income_minor': null,
      'savings_rate_goal_percent': 20,
    });
    await pumpPanel(
      tester,
      const Scaffold(body: SettingsScreen()),
      api: api,
      locale: locale,
      overrides: [
        pictureFilesProvider.overrideWithValue(files),
        pictureImagingProvider.overrideWithValue(imaging),
      ],
    );
    await tester.tap(find.byKey(const Key('settingsSection-institutions')));
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(Key('institutionEdit-$name')));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('institutionEditSave')));
    await tester.pumpAndSettle();
  }

  testWidgets('each institution is listed once with what it holds', (
    tester,
  ) async {
    api.reply('GET', '/institutions', [
      _institution('Banque Montclar', accounts: 2, placements: 1, logoId: 'l1'),
      _institution('Crédit Rivage', accounts: 1, loans: 1),
    ]);
    await open(tester);

    expect(find.text('2 comptes · 1 placement'), findsOneWidget);
    expect(find.text('1 compte · 1 crédit'), findsOneWidget);
    expect(_in('institutionRow-Banque Montclar', _logo), findsOneWidget);
    expect(
      _in('institutionRow-Crédit Rivage', find.text('CR')),
      findsOneWidget,
    );
    expect(find.text('Modifier'), findsNWidgets(2));
  });

  testWidgets('a new name and logo are sent together, only once saved', (
    tester,
  ) async {
    final image = await tester.runAsync(() => createTestImage(width: 40));
    when(() => files.pick()).thenAnswer(
      (_) async => (length: 10, read: () async => Uint8List.fromList([1])),
    );
    when(() => imaging.decode(any())).thenAnswer((_) async => image!);
    when(() => imaging.cropToPng(any(), any())).thenAnswer((_) async => _png);
    api.reply('GET', '/institutions', [
      _institution('Crédit Rivage', accounts: 1, placements: 1, loans: 1),
    ]);
    api.on('PATCH', '/institutions', (_) {
      api.reply('GET', '/institutions', [
        _institution(
          'Banque du Rivage',
          accounts: 1,
          placements: 1,
          loans: 1,
          logoId: 'l1',
        ),
      ]);
      return null;
    });
    await open(tester);
    await edit(tester, 'Crédit Rivage');
    expect(
      find.text('S’applique à 1 compte, 1 placement et 1 crédit.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('institutionEditName')),
      'Banque du Rivage',
    );
    await tester.tap(find.byKey(const Key('institutionLogoChoose')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pictureCropSave')));
    await tester.pumpAndSettle();

    expect(_in('institutionEditModal', _logo), findsOneWidget);
    expect(find.text('Remplacer…'), findsOneWidget);
    expect(api.callsTo('PATCH', '/institutions'), isEmpty);

    await save(tester);

    expect(api.lastBody('PATCH', '/institutions'), {
      'institution': 'Crédit Rivage',
      'name': 'Banque du Rivage',
      'merge': false,
      'logo': base64Encode(_png),
    });
    expect(find.byKey(const Key('institutionEditModal')), findsNothing);
    expect(_in('institutionRow-Banque du Rivage', _logo), findsOneWidget);
  });

  testWidgets('a removed logo is dropped on save', (tester) async {
    api.reply('GET', '/institutions', [
      _institution('Crédit Rivage', accounts: 1, logoId: 'l1'),
    ]);
    api.reply('PATCH', '/institutions');
    await open(tester);
    await edit(tester, 'Crédit Rivage');

    await tester.tap(find.byKey(const Key('institutionLogoRemove')));
    await tester.pumpAndSettle();
    expect(_in('institutionEditModal', find.text('CR')), findsOneWidget);
    await save(tester);

    final body = api.lastBody('PATCH', '/institutions');
    expect(body.containsKey('logo'), isTrue);
    expect(body['logo'], isNull);
  });

  testWidgets('a name already in use asks before merging the two', (
    tester,
  ) async {
    api.reply('GET', '/institutions', [
      _institution('Banque Montclar', accounts: 1, logoId: 'l1'),
      _institution('Montclar', placements: 1),
    ]);
    api.on('PATCH', '/institutions', (call) {
      if (call.json['merge'] == true) return null;
      throw const ApiFailure(
        code: 'INSTITUTION_EXISTS',
        message: 'taken',
        details: {'name': 'Banque Montclar', 'has_logo': true},
      );
    });
    await open(tester);
    await edit(tester, 'Montclar');
    final name = find.byKey(const Key('institutionEditName'));
    await tester.enterText(name, 'banque montclar');
    await save(tester);

    expect(
      find.text(
        'Banque Montclar existe déjà. Montclar sera réuni avec cet '
        'établissement et prendra son logo.',
      ),
      findsOneWidget,
    );
    expect(find.text('Réunir'), findsOneWidget);

    // Another name is another question.
    await tester.enterText(name, 'Montclar Invest');
    await tester.pumpAndSettle();
    expect(find.text('Réunir'), findsNothing);

    await tester.enterText(name, 'banque montclar');
    await save(tester);
    await save(tester);

    expect(api.lastBody('PATCH', '/institutions')['merge'], isTrue);
    expect(find.byKey(const Key('institutionEditModal')), findsNothing);
  });

  testWidgets('a refused picture or save is explained and keeps the form', (
    tester,
  ) async {
    when(() => files.pick()).thenAnswer(
      (_) async => (length: 10, read: () async => Uint8List.fromList([1])),
    );
    when(() => imaging.decode(any())).thenThrow(Exception('not an image'));
    api.reply('GET', '/institutions', [
      _institution('Crédit Rivage', accounts: 1),
    ]);
    api.fail('PATCH', '/institutions');
    await open(tester);
    await edit(tester, 'Crédit Rivage');
    final name = find.byKey(const Key('institutionEditName'));

    await tester.tap(find.byKey(const Key('institutionLogoChoose')));
    await tester.pumpAndSettle();
    expect(
      find.text('Ce fichier n’est pas une image PNG, JPEG ou WebP.'),
      findsOneWidget,
    );

    await tester.enterText(name, '  ');
    await save(tester);
    expect(find.text('Saisissez un nom.'), findsOneWidget);
    expect(api.callsTo('PATCH', '/institutions'), isEmpty);

    await tester.enterText(name, 'Rivage');
    await save(tester);
    expect(
      find.textContaining('L’établissement n’a pas été enregistré.'),
      findsOneWidget,
    );
    expect(find.text('Rivage'), findsOneWidget);
  });

  testWidgets('a list that fails to load can be retried', (tester) async {
    api.fail('GET', '/institutions');
    await open(tester);
    expect(
      find.text('Vos établissements n’ont pas pu être chargés.'),
      findsOneWidget,
    );

    api.reply('GET', '/institutions', [
      _institution('Crédit Rivage', accounts: 1),
    ]);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Crédit Rivage'), findsOneWidget);
  });

  testWidgets('in English, an empty list says what will fill it', (
    tester,
  ) async {
    await open(tester, locale: const Locale('en'));

    expect(find.text('Institutions'), findsNWidgets(2));
    expect(find.text('No institutions yet'), findsOneWidget);
  });

  testWidgets('an account shows its institution’s logo however it is spelt', (
    tester,
  ) async {
    useDesktopSurface(tester);
    final day = DateTime.utc(2026, 5, 14);
    Account account(String id, String institution) => Account(
      id: id,
      name: 'Compte $id',
      type: AccountType.checking,
      institution: institution,
      currency: 'EUR',
      openingBalanceMinor: 0,
      balanceMinor: 1000,
      archived: false,
      createdAt: day,
      updatedAt: day,
    );
    api.reply('GET', '/accounts', [
      accountJson(account('a1', 'Crédit Rivage')),
      accountJson(account('a2', 'credit rivage')),
      accountJson(account('a3', 'Banque Montclar')),
    ]);
    api.reply('GET', '/institutions', [
      _institution(
        'Crédit Rivage',
        names: ['Crédit Rivage', 'credit rivage'],
        accounts: 2,
        logoId: 'l1',
      ),
      _institution('Banque Montclar', accounts: 1),
    ]);
    await pumpPanel(tester, const Scaffold(body: AccountsScreen()), api: api);
    await tester.pumpAndSettle();

    expect(_in('accountRow-a1', _logo), findsOneWidget);
    expect(_in('accountRow-a2', _logo), findsOneWidget);
    expect(_in('accountRow-a3', _logo), findsNothing);
    expect(_in('accountRow-a3', find.text('BM')), findsOneWidget);
  });
}
