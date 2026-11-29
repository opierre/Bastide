import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/monogram_avatar.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/auth/domain/avatar_choice.dart';
import 'package:bastide/features/auth/presentation/avatar_picker.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/auth_api.dart';

class _MockApiClient extends Mock implements ApiClient {}

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'ada',
  locale: 'fr',
  currency: 'EUR',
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

// A 1×1 transparent PNG.

void main() {
  group('AvatarPicker', () {
    late _MockApiClient apiClient;

    setUp(() => apiClient = _MockApiClient());

    Widget wrap({AuthUser user = _user, Locale locale = const Locale('fr')}) {
      when(
        () => apiClient.get('/auth/me'),
      ).thenAnswer((_) async => {'user': userJson(user)});
      return ProviderScope(
        overrides: [
          tokenStoreProvider.overrideWithValue(
            MemoryTokenStore()..token = 'tok-1',
          ),
          apiClientProvider.overrideWithValue(apiClient),
        ],
        child: MaterialApp(
          locale: locale,
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: AvatarPicker()),
        ),
      );
    }

    Finder preview() => find.descendant(
      of: find.byKey(const Key('settingsAvatarPreview')),
      matching: find.byKey(const Key('userAvatarPreset')),
    );

    testWidgets('picking a preset saves it and updates the preview', (
      tester,
    ) async {
      when(
        () => apiClient.put(
          '/auth/me/avatar-choice',
          body: {'avatar': 'preset:cat4'},
        ),
      ).thenAnswer((_) async => {'user': _userJson('preset:cat4')});
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      expect(preview(), findsNothing);

      await tester.tap(
        find.byKey(const Key('settingsAvatarOption-preset:cat4')),
      );
      await tester.pumpAndSettle();

      verify(
        () => apiClient.put(
          '/auth/me/avatar-choice',
          body: {'avatar': 'preset:cat4'},
        ),
      ).called(1);
      expect(preview(), findsOneWidget);
    });

    testWidgets('the monogram option goes back to the monogram', (
      tester,
    ) async {
      when(
        () => apiClient.put(
          '/auth/me/avatar-choice',
          body: {'avatar': 'monogram'},
        ),
      ).thenAnswer((_) async => {'user': _userJson('monogram')});
      await tester.pumpWidget(
        wrap(
          user: const AuthUser(
            id: 'u1',
            email: 'ada@example.com',
            displayName: 'ada',
            locale: 'fr',
            currency: 'EUR',
            avatar: PresetChoice(AvatarPreset.cat2),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(preview(), findsOneWidget);

      await tester.tap(find.byKey(const Key('settingsAvatarOption-monogram')));
      await tester.pumpAndSettle();

      expect(preview(), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('settingsAvatarPreview')),
          matching: find.byType(UserMonogram),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failed save shows the banner and keeps the avatar', (
      tester,
    ) async {
      when(
        () => apiClient.put('/auth/me/avatar-choice', body: any(named: 'body')),
      ).thenThrow(ApiFailure.unknown());
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('settingsAvatarOption-preset:cat6')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text("L’avatar n’a pas pu être enregistré. Réessayez."),
        findsOneWidget,
      );
      expect(preview(), findsNothing);
    });
  });
}
