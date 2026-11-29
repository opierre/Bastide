import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/pictures/pictures.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/auth/domain/avatar_choice.dart';
import 'package:bastide/features/auth/presentation/avatar_picker.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/auth_api.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _MockPictureFiles extends Mock implements PictureFiles {}

class _MockPictureImaging extends Mock implements PictureImaging {}

class _FakeImage extends Fake implements ui.Image {}

AuthUser _user(AvatarChoice avatar) => AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'ada',
  locale: 'fr',
  currency: 'EUR',
  avatar: avatar,
);

Map<String, dynamic> _userJson(String avatar) => {
  'id': 'u1',
  'email': 'ada@example.com',
  'display_name': 'ada',
  'locale': 'fr',
  'currency': 'EUR',
  'avatar': avatar,
  'created_at': '2026-10-09T00:00:00Z',
};

// A 1×1 transparent PNG: what the backend serves back.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

final _cropped = Uint8List.fromList([9, 9, 9]);

ApiBytesResponse _served({String etag = '"1"'}) =>
    ApiBytesResponse(bytes: _png, headers: {'etag': etag});

PickedPictureFile _file(int length) =>
    (length: length, read: () async => Uint8List.fromList([1, 2, 3]));

void main() {
  late _MockApiClient api;
  late _MockPictureFiles files;
  late _MockPictureImaging imaging;

  setUpAll(() {
    registerFallbackValue(_FakeImage());
    registerFallbackValue(Rect.zero);
    registerFallbackValue(Uint8List(0));
  });

  setUp(() {
    api = _MockApiClient();
    files = _MockPictureFiles();
    imaging = _MockPictureImaging();
  });

  List<Override> overrides(AuthUser user) {
    when(
      () => api.get('/auth/me'),
    ).thenAnswer((_) async => {'user': userJson(user)});
    return [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()..token = 'tok-1'),
      apiClientProvider.overrideWithValue(api),
      pictureFilesProvider.overrideWithValue(files),
      pictureImagingProvider.overrideWithValue(imaging),
    ];
  }

  group('AvatarPicker with a picture', () {
    Widget wrap(AuthUser user, {Locale locale = const Locale('fr')}) =>
        ProviderScope(
          overrides: overrides(user),
          child: MaterialApp(
            locale: locale,
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: AvatarPicker()),
          ),
        );

    Finder previewPicture() => find.descendant(
      of: find.byKey(const Key('settingsAvatarPreview')),
      matching: find.byKey(const Key('userAvatarPicture')),
    );

    testWidgets('a picked and cropped picture becomes the avatar', (
      tester,
    ) async {
      final image = await tester.runAsync(() => createTestImage(width: 40));
      when(() => files.pick()).thenAnswer((_) async => _file(10));
      when(() => imaging.decode(any())).thenAnswer((_) async => image!);
      when(
        () => imaging.cropToPng(any(), any()),
      ).thenAnswer((_) async => _cropped);
      when(
        () => api.putMultipart(
          '/auth/me/avatar',
          fileField: 'file',
          fileName: any(named: 'fileName'),
          fileBytes: _cropped,
        ),
      ).thenAnswer((_) async => {'user': _userJson('image')});
      when(
        () => api.getBytes(any(), ifNoneMatch: any(named: 'ifNoneMatch')),
      ).thenAnswer((_) async => _served());
      await tester.pumpWidget(wrap(_user(const MonogramChoice())));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsAvatarChoosePicture')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pictureCropViewport')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pictureCropSave')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pictureCropViewport')), findsNothing);
      expect(previewPicture(), findsOneWidget);
      expect(
        find.byKey(const Key('settingsAvatarRemovePicture')),
        findsOneWidget,
      );
    });

    testWidgets('a too-large file says so and opens no crop step', (
      tester,
    ) async {
      when(
        () => files.pick(),
      ).thenAnswer((_) async => _file(maxPictureUploadBytes + 1));
      await tester.pumpWidget(wrap(_user(const MonogramChoice())));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settingsAvatarChoosePicture')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pictureCropViewport')), findsNothing);
      expect(
        find.text(
          'Cette image est trop lourde : choisissez un fichier de moins de 10\u00A0Mo.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('« Retirer la photo » brings back the previous default', (
      tester,
    ) async {
      when(
        () => api.getBytes(any(), ifNoneMatch: any(named: 'ifNoneMatch')),
      ).thenAnswer((_) async => _served());
      when(
        () => api.delete('/auth/me/avatar'),
      ).thenAnswer((_) async => {'user': _userJson('preset:cat5')});
      await tester.pumpWidget(wrap(_user(const PictureChoice())));
      await tester.pumpAndSettle();
      expect(previewPicture(), findsOneWidget);

      await tester.tap(find.byKey(const Key('settingsAvatarRemovePicture')));
      await tester.pumpAndSettle();

      expect(previewPicture(), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('settingsAvatarPreview')),
          matching: find.byKey(const Key('userAvatarPreset')),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settingsAvatarRemovePicture')),
        findsNothing,
      );
    });
  });
}
