import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app_router.dart';
import 'app/text_scale_provider.dart';
import 'app/theme_mode_provider.dart';
import 'core/backend/backend_providers.dart';
import 'core/l10n/locale_provider.dart';
import 'core/startup/startup_screen.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/motion.dart';
import 'core/theme/text_scale_scope.dart';
import 'l10n/app_localizations.dart';

class BastideApp extends ConsumerWidget {
  const BastideApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final backend = ref.watch(backendControllerProvider);

    // Everything behind the router calls the API, so none of it is built
    // until the backend answers — and all of it goes away if the backend dies.
    final unconfirmedMismatch =
        backend.value?.mismatchedAppVersion != null &&
        !ref.watch(versionWarningDismissedProvider);
    if (backend.isLoading ||
        backend.hasError ||
        !backend.hasValue ||
        unconfirmedMismatch) {
      return MaterialApp(
        onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
        // The startup screen is always dark, like the installer splash it
        // continues, whatever the signed-in user's preference.
        theme: AppTheme.dark,
        themeMode: ThemeMode.dark,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const StartupScreen(),
      );
    }

    return BastideMaterialApp(routerConfig: ref.watch(appRouterProvider));
  }
}

/// The signed-in app's wiring: both themes and the user's mode, the locale
/// and localizations, and the user's text size. Specs pump their panel into
/// it with [home] so they run under the same wiring as the app.
class BastideMaterialApp extends ConsumerWidget {
  const BastideMaterialApp({super.key, this.routerConfig, this.home})
    : assert((routerConfig == null) != (home == null));

  final RouterConfig<Object>? routerConfig;
  final Widget? home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final textScale = ref.watch(textScaleProvider);
    final motion = MotionSpec.of(context);
    // Switching theme cross-fades the colours over `enter` (`00` §13). It
    // is a fade, so it stays under reduced motion.
    final themeAnimationStyle = AnimationStyle(
      duration: motion.duration(MotionKind.appear),
      curve: motion.curve,
    );
    // The user's text size scales every text below the router, chrome
    // included; the startup screen above keeps the reference scale.
    Widget builder(BuildContext context, Widget? child) => AppTextScaleScope(
      factor: textScale,
      child: child ?? const SizedBox.shrink(),
    );
    String title(BuildContext context) =>
        AppLocalizations.of(context)!.appTitle;

    final router = routerConfig;
    if (router != null) {
      return MaterialApp.router(
        onGenerateTitle: title,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        themeAnimationStyle: themeAnimationStyle,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
        builder: builder,
      );
    }
    return MaterialApp(
      onGenerateTitle: title,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      themeAnimationStyle: themeAnimationStyle,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
      builder: builder,
    );
  }
}
