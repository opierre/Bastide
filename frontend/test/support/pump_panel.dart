import 'package:bastide/app.dart';
import 'package:bastide/app/theme_mode_provider.dart';
import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/l10n/locale_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// [home] under the app's own wiring ([BastideMaterialApp]): its themes,
/// localizations and text scale.
///
/// [api] answers the requests, [locale] starts the app in that language, and
/// [theme], when given, pins the theme; left out, it follows the app (the
/// signed-in user's preference, dark before anyone signs in). [retry] stands
/// in for Riverpod's automatic retry, e.g. `(_, _) => null` to show a failed
/// read at once.
///
/// Inside a spec's own [ProviderContainer], give the overrides to that
/// container: the providers it holds never see this scope's.
Widget panelApp(
  Widget home, {
  ApiClient? api,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  List<Override> overrides = const [],
  Duration? Function(int retryCount, Object error)? retry,
}) => _scope(
  BastideMaterialApp(home: home),
  api: api,
  locale: locale,
  theme: theme,
  overrides: overrides,
  retry: retry,
);

/// [panelApp] for a spec that navigates: [router] drives the pages.
Widget routedPanelApp(
  RouterConfig<Object> router, {
  ApiClient? api,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  List<Override> overrides = const [],
  Duration? Function(int retryCount, Object error)? retry,
}) => _scope(
  BastideMaterialApp(routerConfig: router),
  api: api,
  locale: locale,
  theme: theme,
  overrides: overrides,
  retry: retry,
);

Widget _scope(
  Widget app, {
  required ApiClient? api,
  required Locale locale,
  required ThemeMode? theme,
  required List<Override> overrides,
  required Duration? Function(int retryCount, Object error)? retry,
}) => ProviderScope(
  retry: retry,
  overrides: [
    if (api != null) apiClientProvider.overrideWithValue(api),
    localeProvider.overrideWith(() => _StartingLocale(locale)),
    if (theme != null) themeModeProvider.overrideWithValue(theme),
    ...overrides,
  ],
  child: app,
);

/// Pumps [panelApp]: [home] under the app's own wiring.
Future<void> pumpPanel(
  WidgetTester tester,
  Widget home, {
  ApiClient? api,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  List<Override> overrides = const [],
}) => tester.pumpWidget(
  panelApp(home, api: api, locale: locale, theme: theme, overrides: overrides),
);

/// The app's locale controller, starting in [_initial] instead of French.
class _StartingLocale extends LocaleController {
  _StartingLocale(this._initial);

  final Locale _initial;

  @override
  Locale build() => _initial;
}
