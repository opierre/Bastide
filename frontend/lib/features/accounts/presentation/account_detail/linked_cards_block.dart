import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../../core/l10n/date_display.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/amount_text.dart';
import '../../../../core/widgets/app_link.dart';
import '../../../../core/widgets/app_table.dart';
import '../../../../core/widgets/focus_tap.dart';
import '../../../../core/widgets/monogram_avatar.dart';
import '../../../../core/widgets/section_heading.dart';
import '../../../../core/widgets/status_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/account_detail_controller.dart';
import '../../domain/account.dart';
import '../../domain/account_overview.dart';
import '../link_card_dialog.dart';
import '../settlement_rule_dialog.dart';
import 'layout.dart';

// ── 3. Linked cards ─────────────────────────────────────────────────────────

const _cardColumns = [
  AppTableColumn(label: '', flex: 3),
  AppTableColumn(label: '', flex: 2),
  AppTableColumn(label: '', width: 168, numeric: true),
  AppTableColumn(label: '', width: detailChevronColumn, numeric: true),
];

/// The deferred cards an account settles.
class DetailLinkedCardsBlock extends ConsumerWidget {
  const DetailLinkedCardsBlock({super.key, required this.overview});

  final AccountOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    // Offered only when there is a card to link, and never on an archived
    // account, which can no longer settle one.
    final canLink =
        !overview.account.archived &&
        ref.watch(linkableCardsProvider).isNotEmpty;

    return Column(
      key: const Key('accountDetailLinkedCards'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: l10n.accountDetailLinkedTitle,
          trailing: canLink
              ? AppLink(
                  key: const Key('accountDetailLinkCard'),
                  label: l10n.accountDetailLinkCard,
                  small: false,
                  onTap: () => showLinkCardDialog(context, overview.account),
                )
              : null,
        ),
        for (final card in overview.linkedCards)
          _LinkedCardRow(
            card: card,
            currency: overview.account.currency,
            accountId: overview.account.id,
          ),
      ],
    );
  }
}

class _LinkedCardRow extends ConsumerWidget {
  const _LinkedCardRow({
    required this.card,
    required this.currency,
    required this.accountId,
  });

  final LinkedCard card;
  final String currency;

  /// The account being viewed, refreshed once a rule is saved for the card.
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final digits = card.cardLastDigits;
    final debit = card.nextDebitDate;
    // Watched rather than read on tap, so the card's account is loaded by
    // the time the rule dialog needs it.
    final cardAccount = ref.watch(accountByIdProvider(card.accountId));

    return AppTableRow(
      key: Key('accountDetailLinkedCard-${card.accountId}'),
      columns: _cardColumns,
      twoLines: true,
      onTap: () => context.go(AppRoutes.account(card.accountId)),
      cells: [
        Row(
          children: [
            MonogramAvatar(name: card.name),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.name, maxLines: 1),
                  if (digits != null)
                    Text(
                      l10n.accountDetailMaskedNumber(digits),
                      maxLines: 1,
                      style: tabularNumberStyle(
                        textTheme.bodySmall!,
                      ).copyWith(color: colors.textTertiary),
                    ),
                ],
              ),
            ),
          ],
        ),
        Row(
          children: [
            Text(
              l10n.accountDetailDeferredDebit,
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            if (!card.hasRule && cardAccount != null) ...[
              const SizedBox(width: AppSpacing.smPlus),
              Flexible(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: FocusTap(
                    key: Key('accountDetailRuleMissing-${card.accountId}'),
                    radius: AppRadii.item,
                    onTap: () => _openRule(context, cardAccount),
                    child: StatusText(
                      label: l10n.accountDetailRuleMissing,
                      tone: StatusTone.warning,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            AmountText(
              amountMinor: card.cycleMinor,
              currency: currency,
              maxLines: 1,
              style: tabularNumberStyle(textTheme.bodyMedium!),
            ),
            Text(
              debit == null
                  ? l10n.accountDetailNoDebitScheduled
                  : l10n.accountDetailDebitOn(
                      DayMonthFormat.MMMd(detailLocale(context)).format(debit),
                    ),
              maxLines: 1,
              style: context.textStyles.helper,
            ),
          ],
        ),
        Icon(
          FluentIcons.chevron_right_16_regular,
          size: AppSizes.icon,
          color: colors.textTertiary,
          semanticLabel: l10n.accountDetailOpenAccount(card.name),
        ),
      ],
    );
  }

  Future<void> _openRule(BuildContext context, Account cardAccount) async {
    // Opened from the « Règle de règlement à configurer » warning: Bastide
    // proposed the task.
    await showSettlementRuleDialog(context, cardAccount, proposed: true);
  }
}
