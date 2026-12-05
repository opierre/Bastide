/// The accounts feature's published entry point: the only file of
/// `features/accounts/` that code outside it imports (see the architecture
/// skill).
library;

export 'application/accounts_controller.dart' show accountsControllerProvider;
export 'domain/account.dart' show Account, AccountPrefill, AccountType;
export 'presentation/account_detail_screen.dart' show AccountDetailScreen;
export 'presentation/account_detail_top_bar.dart'
    show AccountDetailTitle, AccountDetailTopBarActions;
export 'presentation/account_form.dart' show showAccountForm;
export 'presentation/account_type_label.dart' show accountTypeLabel;
export 'presentation/accounts_screen.dart' show AccountsScreen;
export 'presentation/accounts_top_bar_actions.dart' show AccountsTopBarActions;
export 'presentation/card_settlement_warnings.dart' show CardSettlementWarnings;
