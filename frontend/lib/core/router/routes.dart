/// Every location in the app, in one table shared by the router, the shell
/// and the features.
///
/// A feature that links to another panel reads the location here instead of
/// importing that panel's screen: the route table is app-wide, the screens are
/// each feature's own (see the architecture skill).
abstract final class AppRoutes {
  // Signed out.
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const recoveryCode = '/recovery-code';

  // Overview.
  static const dashboard = '/dashboard';
  static const accounts = '/accounts';
  static const transactions = '/transactions';

  // Manage.
  static const imports = '/imports';
  static const categories = '/categories';
  static const subscriptions = '/subscriptions';
  static const goals = '/goals';

  // Wealth.
  static const mortgages = '/mortgages';
  static const investments = '/investments';
  static const simulations = '/simulations';
  static const networth = '/networth';

  static const settings = '/settings';

  /// The account-detail route pattern; [accountDetailParam] names its id.
  static const accountDetail = '$accounts/:$accountDetailParam';
  static const accountDetailParam = 'accountId';

  /// The detail of account [accountId].
  static String account(String accountId) => '$accounts/$accountId';

  /// The account id in [path] when it is an account's detail, else `null`.
  static String? accountIdFromPath(String path) {
    final segments = Uri.parse(path).pathSegments;
    return segments.length == 2 && '/${segments.first}' == accounts
        ? segments[1]
        : null;
  }

  /// The query parameter that opens Opérations on one operation.
  static const transactionParam = 'operation';

  /// Opérations opened on operation [operationId]: the list narrowed to it,
  /// in the inspector.
  static String transaction(String operationId) => Uri(
    path: transactions,
    queryParameters: {transactionParam: operationId},
  ).toString();

  /// The query parameter, and its value, that open Préférences on the
  /// Revenu déclaré field.
  static const settingsFocusParam = 'focus';
  static const settingsFocusIncome = 'income';

  /// Where every « Déclarer un revenu » action leads: Préférences, scrolled to
  /// Revenu déclaré with its field focused (`09-settings.md` §Préférences).
  static const settingsIncome =
      '$settings?$settingsFocusParam=$settingsFocusIncome';
}
