/// The app's composition root: the router, which puts every feature's screen
/// behind its route in core's table and injects what the shell shows.
///
/// It sits outside `core/` because it is the one place that knows every
/// feature; core itself imports none (see the architecture skill).
library;

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';

import '../core/router/routes.dart';
import '../core/widgets/app_shell.dart';
import '../features/accounts/presentation/account_detail_screen.dart';
import '../features/accounts/presentation/account_detail_top_bar.dart';
import '../features/accounts/presentation/accounts_screen.dart';
import '../features/accounts/presentation/accounts_top_bar_actions.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/application/avatar_picture_controllers.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/recovery_code_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/categories/presentation/categories_screen.dart';
import '../features/categories/presentation/categories_title.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/dashboard/presentation/month_selector.dart';
import '../features/goals/presentation/goals_screen.dart';
import '../features/imports/presentation/imports_screen.dart';
import '../features/mortgages/presentation/mortgages_screen.dart';
import '../features/networth/presentation/networth_screen.dart';
import '../features/placements/presentation/placements_screen.dart';
import '../features/recurring/presentation/subscriptions_screen.dart';
import '../features/rules/rules.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/simulator/presentation/simulator_screen.dart';
import '../features/transactions/application/review_count_provider.dart';
import '../features/transactions/presentation/transactions_screen.dart';

/// Notifies go_router's `redirect` to re-run whenever auth state changes
/// (session restore resolving, login, logout, a recovery code shown or
/// acknowledged) so a single router instance can be reused instead of rebuilt
/// on every state change.
class _AuthRefreshListenable extends ChangeNotifier {
  _AuthRefreshListenable(Ref ref) {
    ref.listen(authControllerProvider, (_, _) => notifyListeners());
    ref.listen(pendingRecoveryCodeProvider, (_, _) => notifyListeners());
  }
}

/// The signed-out screens: reachable without a session, and left for the
/// dashboard as soon as one exists.
const _signedOutPaths = {
  AppRoutes.login,
  AppRoutes.register,
  AppRoutes.forgotPassword,
};

/// The contextual controls each panel contributes to the top bar.
///
/// Resolved from the route here rather than pushed up by the screen: the top
/// bar is built above the content region, so a child cannot fill a parent's
/// slot in the same frame. Each panel's controls are their own widget and watch
/// whatever providers they need, which keeps the shell ignorant of features.
TopBarActionsBuilder? _topBarActions(String path) => switch (path) {
  AppRoutes.dashboard => (context) => const [DashboardTopBarActions()],
  AppRoutes.accounts => (context) => const [AccountsTopBarActions()],
  AppRoutes.transactions => (context) => const [TransactionsTopBarActions()],
  AppRoutes.categories => (context) => const [RulesTopBarActions()],
  AppRoutes.subscriptions => (context) => const [SubscriptionsTopBarActions()],
  AppRoutes.goals => (context) => const [GoalsTopBarActions()],
  AppRoutes.mortgages => (context) => const [MortgagesTopBarActions()],
  AppRoutes.simulations => (context) => const [SimulatorTopBarActions()],
  AppRoutes.investments => (context) => const [PlacementsTopBarActions()],
  AppRoutes.networth => (context) => const [NetworthTopBarActions()],
  _ => switch (AppRoutes.accountIdFromPath(path)) {
    final id? => (context) => [AccountDetailTopBarActions(accountId: id)],
    null => null,
  },
};

/// The top-bar title of the panels that name something more specific than
/// their section; `null` keeps the section's own label.
TopBarTitleBuilder? _topBarTitle(String path) => switch (path) {
  // An open series is a state of the panel, so its crumb and name come from
  // the panel's own title widget rather than from a route.
  AppRoutes.categories => (context) => const CategoriesTitle(),
  AppRoutes.subscriptions => (context) => const SubscriptionsTitle(),
  AppRoutes.mortgages => (context) => const MortgagesTitle(),
  _ => switch (AppRoutes.accountIdFromPath(path)) {
    final id? => (context) => AccountDetailTitle(accountId: id),
    null => null,
  },
};

/// The counts the sidebar shows beside its destinations: the review queue's
/// beside « Transactions », hidden while it loads.
final Map<String, ProviderListenable<int>> _sidebarBadges = {
  AppRoutes.transactions: reviewCountProvider.select(
    (count) => count.value ?? 0,
  ),
};

/// The signed-in user's uploaded picture, for the avatar in the sidebar foot.
final ProviderListenable<Uint8List?> _avatarImage = avatarPictureProvider
    .select((picture) => picture.value?.bytes);

/// Every route's page: changing panel has no transition (`00` §13), so the new
/// panel is drawn on the next frame, where it is, and the old one is gone.
/// Material's default page transition would otherwise play on every route,
/// against « nothing animates on first paint ».
Page<void> _page(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, child: child);

final appRouterProvider = Provider<GoRouter>((ref) {
  final authRefresh = _AuthRefreshListenable(ref);

  return GoRouter(
    initialLocation: AppRoutes.login,
    refreshListenable: authRefresh,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      if (authState.isLoading) return null;

      final isAuthenticated = authState.value != null;
      final location = state.matchedLocation;
      final isSignedOutRoute = _signedOutPaths.contains(location);
      final isRecoveryCodeRoute = location == AppRoutes.recoveryCode;

      if (!isAuthenticated) {
        return isSignedOutRoute ? null : AppRoutes.login;
      }
      // A fresh recovery code exists only in memory; hold the user on it until
      // they confirm they've kept it.
      if (ref.read(pendingRecoveryCodeProvider) != null) {
        return isRecoveryCodeRoute ? null : AppRoutes.recoveryCode;
      }
      if (isSignedOutRoute || isRecoveryCodeRoute) return AppRoutes.dashboard;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => _page(state, const LoginScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => _page(state, const RegisterScreen()),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) =>
            _page(state, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: AppRoutes.recoveryCode,
        pageBuilder: (context, state) =>
            _page(state, const RecoveryCodeScreen()),
      ),
      ShellRoute(
        // The shell is a page of its own above the sign-in screens: signing
        // in shows it on the next frame too.
        pageBuilder: (context, state, child) => _page(
          state,
          AppShell(
            currentPath: state.matchedLocation,
            onNavigate: (path) => context.go(path),
            actionsBuilder: _topBarActions(state.matchedLocation),
            titleBuilder: _topBarTitle(state.matchedLocation),
            badges: _sidebarBadges,
            avatarImage: _avatarImage,
            onSignOut: () => ref.read(authControllerProvider.notifier).logout(),
            child: child,
          ),
        ),
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (context, state) =>
                _page(state, const DashboardScreen()),
          ),
          GoRoute(
            path: AppRoutes.accounts,
            pageBuilder: (context, state) =>
                _page(state, const AccountsScreen()),
          ),
          GoRoute(
            path: AppRoutes.accountDetail,
            pageBuilder: (context, state) => _page(
              state,
              AccountDetailScreen(
                accountId: state.pathParameters[AppRoutes.accountDetailParam]!,
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.transactions,
            pageBuilder: (context, state) => _page(
              state,
              TransactionsScreen(
                operationId:
                    state.uri.queryParameters[AppRoutes.transactionParam],
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.imports,
            pageBuilder: (context, state) =>
                _page(state, const ImportsScreen()),
          ),
          GoRoute(
            path: AppRoutes.categories,
            pageBuilder: (context, state) =>
                _page(state, const CategoriesScreen()),
          ),
          GoRoute(
            path: AppRoutes.subscriptions,
            pageBuilder: (context, state) =>
                _page(state, const SubscriptionsScreen()),
          ),
          GoRoute(
            path: AppRoutes.goals,
            pageBuilder: (context, state) => _page(state, const GoalsScreen()),
          ),
          GoRoute(
            path: AppRoutes.mortgages,
            pageBuilder: (context, state) =>
                _page(state, const MortgagesScreen()),
          ),
          GoRoute(
            path: AppRoutes.investments,
            pageBuilder: (context, state) =>
                _page(state, const PlacementsScreen()),
          ),
          GoRoute(
            path: AppRoutes.simulations,
            pageBuilder: (context, state) =>
                _page(state, const SimulatorScreen()),
          ),
          GoRoute(
            path: AppRoutes.networth,
            pageBuilder: (context, state) =>
                _page(state, const NetworthScreen()),
          ),
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _page(
              state,
              SettingsScreen(
                focusIncome:
                    state.uri.queryParameters[AppRoutes.settingsFocusParam] ==
                    AppRoutes.settingsFocusIncome,
              ),
            ),
          ),
        ],
      ),
    ],
  );
});
