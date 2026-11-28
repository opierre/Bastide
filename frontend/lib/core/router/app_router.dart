import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/accounts/presentation/account_detail_screen.dart';
import '../../features/accounts/presentation/account_detail_top_bar.dart';
import '../../features/accounts/presentation/accounts_screen.dart';
import '../../features/accounts/presentation/accounts_top_bar_actions.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/recovery_code_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/categories/presentation/categories_screen.dart';
import '../../features/categories/presentation/categories_top_bar_actions.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/dashboard/presentation/month_selector.dart';
import '../../features/goals/presentation/goals_screen.dart';
import '../../features/imports/presentation/imports_screen.dart';
import '../../features/mortgages/presentation/mortgages_screen.dart';
import '../../features/networth/presentation/networth_screen.dart';
import '../../features/placements/presentation/placements_screen.dart';
import '../../features/recurring/presentation/subscriptions_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/simulator/presentation/simulator_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';
import '../widgets/app_shell.dart';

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
  LoginScreen.path,
  RegisterScreen.path,
  ForgotPasswordScreen.path,
};

/// The contextual controls each panel contributes to the top bar.
///
/// Resolved from the route here rather than pushed up by the screen: the top
/// bar is built above the content region, so a child cannot fill a parent's
/// slot in the same frame. Each panel's controls are their own widget and watch
/// whatever providers they need, which keeps the shell ignorant of features.
TopBarActionsBuilder? _topBarActions(String path) => switch (path) {
  '/dashboard' => (context) => const [DashboardTopBarActions()],
  '/accounts' => (context) => const [AccountsTopBarActions()],
  '/transactions' => (context) => const [TransactionsTopBarActions()],
  '/categories' => (context) => const [CategoriesTopBarActions()],
  '/subscriptions' => (context) => const [SubscriptionsTopBarActions()],
  '/goals' => (context) => const [GoalsTopBarActions()],
  '/mortgages' => (context) => const [MortgagesTopBarActions()],
  '/simulations' => (context) => const [SimulatorTopBarActions()],
  '/investments' => (context) => const [PlacementsTopBarActions()],
  '/networth' => (context) => const [NetworthTopBarActions()],
  _ => switch (AccountDetailScreen.idFromPath(path)) {
    final id? => (context) => [AccountDetailTopBarActions(accountId: id)],
    null => null,
  },
};

/// The top-bar title of the panels that name something more specific than
/// their section; `null` keeps the section's own label.
TopBarTitleBuilder? _topBarTitle(String path) => switch (path) {
  // An open series is a state of the panel, so its crumb and name come from
  // the panel's own title widget rather than from a route.
  '/categories' => (context) => const CategoriesTitle(),
  '/subscriptions' => (context) => const SubscriptionsTitle(),
  '/mortgages' => (context) => const MortgagesTitle(),
  _ => switch (AccountDetailScreen.idFromPath(path)) {
    final id? => (context) => AccountDetailTitle(accountId: id),
    null => null,
  },
};

/// Every route's page: changing panel has no transition (`00` §13), so the new
/// panel is drawn on the next frame, where it is, and the old one is gone.
/// Material's default page transition would otherwise play on every route,
/// against « nothing animates on first paint ».
Page<void> _page(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, child: child);

final appRouterProvider = Provider<GoRouter>((ref) {
  final authRefresh = _AuthRefreshListenable(ref);

  return GoRouter(
    initialLocation: LoginScreen.path,
    refreshListenable: authRefresh,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      if (authState.isLoading) return null;

      final isAuthenticated = authState.value != null;
      final location = state.matchedLocation;
      final isSignedOutRoute = _signedOutPaths.contains(location);
      final isRecoveryCodeRoute = location == RecoveryCodeScreen.path;

      if (!isAuthenticated) {
        return isSignedOutRoute ? null : LoginScreen.path;
      }
      // A fresh recovery code exists only in memory; hold the user on it until
      // they confirm they've kept it.
      if (ref.read(pendingRecoveryCodeProvider) != null) {
        return isRecoveryCodeRoute ? null : RecoveryCodeScreen.path;
      }
      if (isSignedOutRoute || isRecoveryCodeRoute) return DashboardScreen.path;
      return null;
    },
    routes: [
      GoRoute(
        path: LoginScreen.path,
        pageBuilder: (context, state) => _page(state, const LoginScreen()),
      ),
      GoRoute(
        path: RegisterScreen.path,
        pageBuilder: (context, state) => _page(state, const RegisterScreen()),
      ),
      GoRoute(
        path: ForgotPasswordScreen.path,
        pageBuilder: (context, state) =>
            _page(state, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: RecoveryCodeScreen.path,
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
            child: child,
          ),
        ),
        routes: [
          GoRoute(
            path: DashboardScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const DashboardScreen()),
          ),
          GoRoute(
            path: AccountsScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const AccountsScreen()),
          ),
          GoRoute(
            path: AccountDetailScreen.path,
            pageBuilder: (context, state) => _page(
              state,
              AccountDetailScreen(
                accountId: state.pathParameters['accountId']!,
              ),
            ),
          ),
          GoRoute(
            path: TransactionsScreen.path,
            pageBuilder: (context, state) => _page(
              state,
              TransactionsScreen(
                operationId: state
                    .uri
                    .queryParameters[TransactionsScreen.operationParam],
              ),
            ),
          ),
          GoRoute(
            path: ImportsScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const ImportsScreen()),
          ),
          GoRoute(
            path: CategoriesScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const CategoriesScreen()),
          ),
          GoRoute(
            path: SubscriptionsScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const SubscriptionsScreen()),
          ),
          GoRoute(
            path: GoalsScreen.path,
            pageBuilder: (context, state) => _page(state, const GoalsScreen()),
          ),
          GoRoute(
            path: MortgagesScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const MortgagesScreen()),
          ),
          GoRoute(
            path: PlacementsScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const PlacementsScreen()),
          ),
          GoRoute(
            path: SimulatorScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const SimulatorScreen()),
          ),
          GoRoute(
            path: NetworthScreen.path,
            pageBuilder: (context, state) =>
                _page(state, const NetworthScreen()),
          ),
          GoRoute(
            path: SettingsScreen.path,
            pageBuilder: (context, state) => _page(
              state,
              SettingsScreen(
                focusIncome:
                    state.uri.queryParameters[SettingsScreen.focusParam] ==
                    SettingsScreen.focusIncomeValue,
              ),
            ),
          ),
        ],
      ),
    ],
  );
});
