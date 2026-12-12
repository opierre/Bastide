import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../../core/l10n/date_display.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/amount_text.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_table.dart';
import '../../../../core/widgets/monogram_avatar.dart';
import '../../../../core/widgets/note_line.dart';
import '../../../../core/widgets/section_heading.dart';
import '../../../../core/widgets/status_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/account_detail_controller.dart';
import '../../domain/account.dart';
import '../../domain/account_overview.dart';
import '../settlement_rule_dialog.dart';
import 'layout.dart';

// ── 3. A card's settlement account ─────────────────────────────────────────

const _payingColumns = [
  AppTableColumn(label: ''),
  AppTableColumn(label: '', width: detailAmountColumn, numeric: true),
  AppTableColumn(label: '', width: detailChevronColumn, numeric: true),
];

/// The account a card settles on, and its settlement rule.
class DetailSettlementBlock extends ConsumerWidget {
  const DetailSettlementBlock({
    super.key,
    required this.card,
    required this.settlement,
  });

  final Account card;
  final CardSettlement settlement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final paying = ref.watch(accountByIdProvider(settlement.payingAccountId));
    final rule = settlement.rule;
    final ruleActive = rule != null && rule.enabled;

    final String? ruleText;
    if (!ruleActive) {
      ruleText = null;
    } else if (rule.appliesFrom case final from?) {
      ruleText = l10n.accountDetailRuleSummary(
        rule.pattern,
        DayMonthFormat.yMMMd(detailLocale(context)).format(from),
      );
    } else {
      ruleText = l10n.accountDetailRuleSummaryUndated(rule.pattern);
    }

    return Column(
      key: const Key('accountDetailSettlement'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(title: l10n.accountDetailSettleTitle),
        if (paying == null)
          NoteLine(text: l10n.accountDetailNoPayingAccount)
        else
          AppTableRow(
            key: Key('accountDetailPayingAccount-${paying.id}'),
            columns: _payingColumns,
            onTap: () => context.go(AppRoutes.account(paying.id)),
            cells: [
              Row(
                children: [
                  MonogramAvatar(name: paying.name),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(child: Text(paying.name)),
                ],
              ),
              // A balance in a row is neutral unless negative (`00` §2.3).
              AmountText(
                amountMinor: paying.balanceMinor,
                currency: paying.currency,
                colorize: paying.balanceMinor < 0,
                maxLines: 1,
                style: tabularNumberStyle(
                  textTheme.bodyMedium!,
                ).copyWith(color: paying.balanceMinor < 0 ? null : colors.text),
              ),
              Icon(
                FluentIcons.chevron_right_16_regular,
                size: AppSizes.icon,
                color: colors.textTertiary,
                semanticLabel: l10n.accountDetailOpenAccount(paying.name),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.smPlus),
        Row(
          children: [
            Expanded(
              child: ruleText == null
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: StatusText(
                        key: const Key('accountDetailRuleSummary'),
                        label: l10n.accountDetailRuleMissing,
                        tone: StatusTone.warning,
                      ),
                    )
                  : Text(
                      ruleText,
                      key: const Key('accountDetailRuleSummary'),
                      style: context.textStyles.statLabel,
                    ),
            ),
            const SizedBox(width: AppSpacing.md),
            AppButton(
              key: const Key('accountDetailEditRule'),
              label: rule == null
                  ? l10n.accountDetailSetUpRule
                  : l10n.accountDetailEditRule,
              onPressed: () async {
                await showSettlementRuleDialog(context, card);
              },
            ),
          ],
        ),
      ],
    );
  }
}
