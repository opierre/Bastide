import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/accounts_repository.dart';
import '../domain/account.dart';

/// Accounts list state: `AsyncValue<List<Account>>` per the flutter-frontend
/// skill. Mutations (`create`/`update`/`archive`) only replace `state` on
/// success, so a failed edit or archive surfaces to the caller (the form or
/// screen) as a thrown [ApiFailure] without discarding the already-loaded
/// list — unlike `AuthController`, a single account action failing shouldn't
/// blank out the whole panel.
class AccountsController extends AsyncNotifier<List<Account>> {
  @override
  Future<List<Account>> build() {
    // Balances are computed from the ledger.
    ref.reloadOn(const {DataChange.ledger, DataChange.institutions});
    return ref.read(accountsRepositoryProvider).list();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(accountsRepositoryProvider).list(),
    );
  }

  /// Creates an account and returns it, so a caller that needs the new id —
  /// the imports panel, staging a statement for an account it just created —
  /// doesn't have to search the refreshed list for it.
  Future<Account> create({
    required String name,
    required AccountType type,
    required String institution,
    required int openingBalanceMinor,
    String? ofxAccountId,
    String? currency,
    String? settlementAccountId,
  }) async {
    final account = await ref
        .read(accountsRepositoryProvider)
        .create(
          name: name,
          type: type,
          institution: institution,
          openingBalanceMinor: openingBalanceMinor,
          ofxAccountId: ofxAccountId,
          currency: currency,
          settlementAccountId: settlementAccountId,
        );
    state = AsyncValue.data([...?state.value, account]);
    _reportBalances();
    return account;
  }

  Future<void> updateAccount(
    String id, {
    required String name,
    required AccountType type,
    required String institution,
    required int openingBalanceMinor,
    String? settlementAccountId,
  }) async {
    final updated = await ref
        .read(accountsRepositoryProvider)
        .update(
          id,
          name: name,
          type: type,
          institution: institution,
          openingBalanceMinor: openingBalanceMinor,
          settlementAccountId: settlementAccountId,
        );
    state = AsyncValue.data([
      for (final account in state.value ?? const <Account>[])
        if (account.id == id) updated else account,
    ]);
    _reportBalances();
  }

  /// Links deferred card [cardId] to [settlementAccountId], from that account's
  /// detail. The caller refreshes the account's overview, which lists it.
  Future<void> linkCard(String cardId, String settlementAccountId) async {
    final updated = await ref
        .read(accountsRepositoryProvider)
        .linkCard(cardId, settlementAccountId);
    state = AsyncValue.data([
      for (final account in state.value ?? const <Account>[])
        if (account.id == cardId) updated else account,
    ]);
    _reportBalances();
  }

  Future<void> archive(String id) async {
    await ref.read(accountsRepositoryProvider).archive(id);
    state = AsyncValue.data(
      (state.value ?? const <Account>[])
          .where((account) => account.id != id)
          .toList(),
    );
    _reportBalances();
  }

  /// Any account write moves what the balances add up to (Synthèse), and a
  /// card's settlement account, or the card itself, may just have changed.
  void _reportBalances() => ref.reportChange(DataChange.balances);
}

final accountsControllerProvider =
    AsyncNotifierProvider<AccountsController, List<Account>>(
      AccountsController.new,
    );
