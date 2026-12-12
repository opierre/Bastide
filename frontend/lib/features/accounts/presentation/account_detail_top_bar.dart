import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/shell/app_shell.dart';
import '../../../l10n/app_localizations.dart';
import '../application/account_detail_controller.dart';
import '../domain/account.dart';
import 'account_archive.dart';
import 'account_form.dart';

/// The account detail's title-bar title: « Comptes / » leading back to the
/// list, then the account's name (`docs/design/16-account-detail.md`).
class AccountDetailTitle extends ConsumerWidget {
  const AccountDetailTitle({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final account = ref.watch(accountByIdProvider(accountId));

    return TitleBarTitle(
      key: const Key('accountDetailTitle'),
      crumb: TitleBarCrumb(
        label: l10n.navAccounts,
        onTap: () => context.go('/accounts'),
      ),
      title: account?.name ?? '',
    );
  }
}

/// The account detail's contextual controls (`16` § Title bar): a secondary
/// « Modifier » opening the account form, then a secondary « Archiver ».
/// No delete.
class AccountDetailTopBarActions extends ConsumerStatefulWidget {
  const AccountDetailTopBarActions({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<AccountDetailTopBarActions> createState() =>
      _AccountDetailTopBarActionsState();
}

class _AccountDetailTopBarActionsState
    extends ConsumerState<AccountDetailTopBarActions> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = ref.watch(accountByIdProvider(widget.accountId));
    if (account == null) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          key: const Key('accountDetailEdit'),
          label: l10n.accountEdit,
          icon: FluentIcons.edit_16_regular,
          onPressed: () async {
            await showAccountForm(context, initial: account);
          },
        ),
        const SizedBox(width: AppSpacing.sm),
        AppButton(
          key: const Key('accountDetailArchive'),
          label: l10n.accountArchive,
          icon: FluentIcons.archive_16_regular,
          onPressed: () => _archive(account),
        ),
      ],
    );
  }

  Future<void> _archive(Account account) async {
    final archived = await confirmArchiveAccount(context, ref, account);
    // An archived account has no detail to stay on.
    if (archived && mounted) context.go('/accounts');
  }
}
