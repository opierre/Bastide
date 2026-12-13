import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/widgets/app_link.dart';
import '../../../../core/widgets/section_heading.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../transactions/transactions.dart';
import '../../application/account_detail_controller.dart';
import '../account_error_localizer.dart';

// ── 4. Operations ───────────────────────────────────────────────────────────

/// The account's latest operations.
class DetailOperationsBlock extends ConsumerWidget {
  const DetailOperationsBlock({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final transactions = ref.watch(
      recentAccountTransactionsProvider(accountId),
    );
    final cards = ref.watch(linkedCardsByIdProvider(accountId));

    return Column(
      key: const Key('accountDetailRecent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: l10n.accountDetailRecentTitle,
          trailing: AppLink(
            key: const Key('accountDetailSeeAll'),
            label: l10n.accountDetailSeeAll,
            onTap: () {
              ref
                  .read(transactionFiltersProvider.notifier)
                  .showAccount(accountId);
              context.go(AppRoutes.transactions);
            },
          ),
        ),
        OperationsTable(
          transactions: transactions,
          emptyKey: const Key('accountDetailNoTransactions'),
          errorText: (error) => localizeAccountError(l10n, error),
          cards: cards,
        ),
      ],
    );
  }
}
