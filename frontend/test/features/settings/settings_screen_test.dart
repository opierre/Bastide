import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/app_info.dart';
import 'package:bastide/core/l10n/locale_provider.dart';
import 'package:bastide/core/session/current_user_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/money_field.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/settings/application/about_info.dart';
import 'package:bastide/features/settings/application/settings_controller.dart';
import 'package:bastide/features/settings/presentation/settings_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/desktop_surface.dart';

class _MockApiClient extends Mock implements ApiClient {}

const _user = AuthUser(
  id: 'u1',
  email: 'camille.dubois@example.com',
  displayName: 'Camille Dubois',
  locale: 'fr',
  currency: 'EUR',
);

/// An invented data folder, away from the default one as `--data-dir` would
/// put it: the row must show what the backend reports, not a derived path.
const _dataDir = '/srv/camille/bastide-data';

Map<String, dynamic> _settingsJson({int? income, int savingsGoal = 20}) => {
  'ai_enabled': false,
  'inference_base_url': 'http://127.0.0.1:11434/v1',
  'model_tag': null,
  'confidence_threshold': 0.8,
  'declared_monthly_income_minor': income,
  'savings_rate_goal_percent': savingsGoal,
};

/// Mounts the screen under the real [localeProvider] so switching the language
/// re-renders it exactly as it would in the app.
class _Harness extends ConsumerWidget {
  const _Harness({this.theme, this.focusIncome = false});

  final ThemeData? theme;
  final bool focusIncome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      locale: ref.watch(localeProvider),
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SettingsScreen(focusIncome: focusIncome)),
    );
  }
}

late _MockApiClient _api;

Widget _wrap({
  Future<String> Function()? readVersion,
  ThemeData? theme,
  int? income,
  int savingsGoal = 20,
  bool dataLocationFails = false,
  List<String>? openedFolders,
  bool focusIncome = false,
}) {
  _api = _MockApiClient();
  when(() => _api.get('/settings')).thenAnswer(
    (_) async => _settingsJson(income: income, savingsGoal: savingsGoal),
  );
  when(
    () => _api.get('/settings/updates'),
  ).thenAnswer((_) async => {'enabled': false, 'current_version': '0.1.0'});
  when(() => _api.get('/settings/data-location')).thenAnswer(
    (_) async => dataLocationFails
        ? throw StateError('backend unreachable')
        : {'db_path': '$_dataDir/bastide.db', 'data_dir': _dataDir},
  );
  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWithValue(_user),
      apiClientProvider.overrideWithValue(_api),
      appVersionProvider.overrideWith(
        (ref) => (readVersion ?? () async => '0.1.0')(),
      ),
      operatingSystemProvider.overrideWithValue('linux'),
      openFolderProvider.overrideWithValue(
        (dir) async => openedFolders?.add(dir),
      ),
    ],
    child: _Harness(theme: theme, focusIncome: focusIncome),
  );
}

Future<void> _open(WidgetTester tester, SettingsSection section) async {
  await tester.tap(find.byKey(Key('settingsSection-${section.name}')));
  await tester.pumpAndSettle();
}

/// The amount field under [key] is the shared [MoneyField], right-aligned.
void _expectSharedAmountField(WidgetTester tester, String key) {
  expect(tester.widget(find.byKey(Key(key))), isA<MoneyField>(), reason: key);
  expect(
    tester
        .widget<TextField>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(TextField),
          ),
        )
        .textAlign,
    TextAlign.end,
    reason: key,
  );
}

void main() {
  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  testWidgets('switching the language applies immediately, including formats', (
    tester,
  ) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();

    expect(find.text('Langue'), findsOneWidget);
    expect(find.text('14\u00A0mai 2026 · 14/05/2026'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settingsLocaleEnglishOption')));
    await tester.pumpAndSettle();

    // The promise under the control is "applies immediately": no save step.
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('May\u00A014, 2026 · 5/14/2026'), findsOneWidget);
    expect(find.text('Display'), findsOneWidget);
  });

  testWidgets('dragging the goal saves it once, as a whole percent', (
    tester,
  ) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();
    when(
      () => _api.patch('/settings', body: any(named: 'body')),
    ).thenAnswer((_) async => _settingsJson(savingsGoal: 50));

    // Far past the end: the slider stops at its 50 % maximum.
    await tester.drag(
      find.byKey(const Key('settingsSavingsGoalSlider')),
      const Offset(600, 0),
    );
    await tester.pump(settingsPatchDebounce * 2);
    await tester.pumpAndSettle();

    verify(
      () => _api.patch('/settings', body: {'savings_rate_goal_percent': 50}),
    ).called(1);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('settingsSavingsGoalValue')))
          .data,
      NumberFormat.percentPattern('fr').format(0.5),
    );
  });

  testWidgets('the declared income is shown and saved on submit', (
    tester,
  ) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(income: 320000));
    await tester.pumpAndSettle();
    when(
      () => _api.patch('/settings', body: any(named: 'body')),
    ).thenAnswer((_) async => _settingsJson(income: 410050));

    final field = find.descendant(
      of: find.byKey(const Key('settingsIncomeField')),
      matching: find.byType(EditableText),
    );
    // Seeded in the locale's spelling and right-aligned in the shared amount
    // field, like every other amount input.
    expect(tester.widget<EditableText>(field).controller.text, '3\u202F200');
    _expectSharedAmountField(tester, 'settingsIncomeField');

    await tester.enterText(field, '4100,50');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    verify(
      () => _api.patch(
        '/settings',
        body: {'declared_monthly_income_minor': 410050},
      ),
    ).called(1);
  });

  testWidgets(
    'opened from « Déclarer un revenu », the income field is shown and focused',
    (tester) async {
      // A short window: Revenu déclaré, the last row, starts below the fold.
      tester.view.physicalSize = const Size(1200, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(income: 320000, focusIncome: true));
      await tester.pumpAndSettle();

      final field = find.descendant(
        of: find.byKey(const Key('settingsIncomeField')),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
      final rect = tester.getRect(field);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(420));
    },
  );

  testWidgets('an emptied income field clears the declaration', (tester) async {
    useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(income: 320000));
    await tester.pumpAndSettle();
    when(
      () => _api.patch('/settings', body: any(named: 'body')),
    ).thenAnswer((_) async => _settingsJson());

    final field = find.descendant(
      of: find.byKey(const Key('settingsIncomeField')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(field, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    verify(
      () => _api.patch(
        '/settings',
        body: {'declared_monthly_income_minor': null},
      ),
    ).called(1);
  });

  testWidgets('À propos opens the data folder the backend reports', (
    tester,
  ) async {
    useDesktopSurface(tester);
    final opened = <String>[];
    await tester.pumpWidget(_wrap(openedFolders: opened));
    await tester.pumpAndSettle();
    await _open(tester, SettingsSection.about);

    await tester.ensureVisible(find.byKey(const Key('settingsAboutDataOpen')));
    await tester.tap(find.byKey(const Key('settingsAboutDataOpen')));
    await tester.pump();

    expect(opened, [_dataDir]);
  });
}
