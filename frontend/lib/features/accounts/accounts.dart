/// What the accounts feature publishes to the other features. Anything not
/// exported here is the feature's own (see `test/architecture_spec.dart`).
library;

export 'application/accounts_controller.dart' show accountsControllerProvider;
export 'data/accounts_repository.dart' show accountsRepositoryProvider;
export 'domain/account.dart' show Account, AccountPrefill, AccountType;
export 'presentation/account_form.dart' show showAccountForm;
export 'presentation/account_type_label.dart' show accountTypeLabel;
export 'presentation/card_settlement_warnings.dart' show CardSettlementWarnings;
