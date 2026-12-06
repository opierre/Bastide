/// Every location in the app, in one table the router and the features share.
///
/// A feature links to another panel through this table, never by importing
/// that panel's screen: features don't import each other (see the
/// architecture skill), and the router reads the same constants, so a path is
/// spelled once.
abstract final class AppRoutes {
  // The signed-out screens.
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const recoveryCode = '/recovery-code';

  // The panels behind the shell.
  static const dashboard = '/dashboard';
  static const accounts = '/accounts';
  static const transactions = '/transactions';
  static const imports = '/imports';
  static const categories = '/categories';
  static const subscriptions = '/subscriptions';
  static const goals = '/goals';
  static const mortgages = '/mortgages';
  static const investments = '/investments';
  static const simulations = '/simulations';
  static const networth = '/networth';
  static const settings = '/settings';

  /// An account's detail, as a route pattern; [account] builds a location.
  static const accountDetail = '$accounts/:accountId';

  /// The detail of account [accountId].
  static String account(String accountId) => '$accounts/$accountId';

  /// The account id in [path] when it is an account's detail, else `null`.
  static String? accountIdFromPath(String path) {
    final segments = Uri.parse(path).pathSegments;
    return segments.length == 2 && segments.first == 'accounts'
        ? segments[1]
        : null;
  }

  /// The query parameter carrying the operation [transaction] opens.
  static const transactionOperationParam = 'operation';

  /// The transactions panel opened on operation [operationId].
  static String transaction(String operationId) => Uri(
    path: transactions,
    queryParameters: {transactionOperationParam: operationId},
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
