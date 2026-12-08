import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/destructive_confirm.dart';
import '../../../l10n/app_localizations.dart';
import '../application/accounts_controller.dart';
import '../domain/account.dart';
import 'account_error_localizer.dart';

/// « Archiver ce compte ? » (`05-accounts.md`), then archives [account].
/// Resolves to whether it was archived.
///
/// A reversible confirmation, so the primary stays in ink and takes the
/// initial focus; a failed archive stays in the modal as its save error.
/// Archive, never delete: an account's transactions are history, and
/// deleting it would take them with it. Shared by the accounts list and the
/// account detail, so the question reads the same from either.
Future<bool> confirmArchiveAccount(
  BuildContext context,
  WidgetRef ref,
  Account account,
) {
  final l10n = AppLocalizations.of(context)!;
  return showDestructiveConfirm(
    context,
    title: l10n.accountArchiveConfirmTitle,
    lead: Text(l10n.accountArchiveConfirmBody),
    confirmLabel: l10n.accountArchive,
    reversible: true,
    width: AppModalSizes.w420,
    onConfirm: () =>
        ref.read(accountsControllerProvider.notifier).archive(account.id),
    describe: (error) => localizeAccountError(l10n, error),
    modalKey: const Key('accountArchiveModal'),
    cancelKey: const Key('accountArchiveCancelButton'),
    confirmKey: const Key('accountArchiveConfirmButton'),
  );
}
