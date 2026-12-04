import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/clock/clock_provider.dart';
import '../../../../core/l10n/date_display.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/amount_text.dart';
import '../../../../core/widgets/app_link.dart';
import '../../../../core/widgets/summary_line.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../imports/presentation/imports_screen.dart';
import '../../domain/account_overview.dart';
import '../account_type_label.dart';
import 'layout.dart';

/// The room the summary line keeps for its two right-hand lines, which wrap
/// within it.
const _factsMinWidth = 240.0;

// ── 1. Summary line ─────────────────────────────────────────────────────────

/// The account detail's summary line: the headline balance (or open cycle),
/// the month's or cycles' figures, and the account's facts.
class DetailSummaryLine extends ConsumerWidget {
  const DetailSummaryLine({super.key, required this.overview});

  final AccountOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final locale = detailLocale(context);
    final account = overview.account;
    final currency = account.currency;
    final settlement = overview.settlement;
    final minor = tabularNumberStyle(textTheme.headlineMedium!);

    Widget amount(int? value) => value == null
        ? Text(l10n.accountDetailNoStats, style: minor)
        : AmountText(
            amountMinor: value,
            currency: currency,
            showPositiveSign: true,
            colorize: false,
            maxLines: 1,
            style: minor,
          );

    // The headline is the one place a positive balance takes `positive`
    // (`00` §2.3); a card's open cycle is spending, so it reads `negative`.
    final lead = SummaryItem(
      labelGap: AppSpacing.xs,
      key: const Key('accountDetailHeadline'),
      label: settlement == null
          ? l10n.accountDetailBalanceOn(
              DayMonthFormat.yMMMMd(
                locale,
              ).format(overview.balanceDate ?? ref.watch(clockProvider)()),
            )
          : l10n.accountDetailCycleLabel,
      figure: AmountText(
        amountMinor: settlement?.currentCycleMinor ?? account.balanceMinor,
        currency: currency,
        showPositiveSign: true,
        maxLines: 1,
        style: tabularNumberStyle(textTheme.displayLarge!),
      ),
    );

    final List<Widget> items;
    if (settlement == null) {
      final month = DateFormat.MMMM(locale).format(overview.month.since);
      items = [
        SummaryItem(
          labelGap: AppSpacing.xs,
          key: const Key('accountDetailMonthInflow'),
          label: l10n.accountDetailMonthInflow(month),
          figure: amount(overview.month.inflowMinor),
        ),
        SummaryItem(
          labelGap: AppSpacing.xs,
          key: const Key('accountDetailMonthOutflow'),
          label: l10n.accountDetailMonthOutflow(month),
          figure: amount(overview.month.outflowMinor),
        ),
        SummaryItem(
          labelGap: AppSpacing.xs,
          key: const Key('accountDetailMonthNet'),
          label: l10n.accountDetailNet,
          figure: amount(overview.month.netMinor),
        ),
      ];
    } else {
      final debit = settlement.nextDebitDate;
      items = [
        SummaryItem(
          labelGap: AppSpacing.xs,
          key: const Key('accountDetailPreviousCycle'),
          label: l10n.accountDetailPreviousCycle,
          figure: amount(settlement.lastClosed?.amountMinor),
        ),
        SummaryItem(
          labelGap: AppSpacing.xs,
          key: const Key('accountDetailCycleAverage'),
          label: l10n.accountDetailCycleAverage(averagedCycles),
          figure: amount(settlement.averageClosedMinor),
        ),
        SummaryItem(
          labelGap: AppSpacing.xs,
          key: const Key('accountDetailDebitDate'),
          label: l10n.accountDetailDebitDateLabel,
          figure: Text(
            debit == null
                ? l10n.accountDetailNoStats
                : DayMonthFormat.MMMd(locale).format(debit),
            style: minor,
          ),
        ),
      ];
    }

    // The figures share one height, so the hairlines between them run from
    // the top of the lead label to the foot of the figures.
    final figures = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          lead,
          for (final item in items) ...[const SummaryHairline(), item],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // At 1440 px the figures fit at their size; a narrower window
          // shrinks them rather than truncating a figure.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth - _factsMinWidth - AppSpacing.xxl,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: figures,
            ),
          ),
          const SizedBox(width: AppSpacing.xxl),
          Expanded(child: _AccountFacts(overview: overview)),
        ],
      ),
    );
  }
}

/// The two right-aligned lines closing the summary line: the bank and type,
/// then how far the history goes and when it was last imported. French runs
/// long: they wrap, never truncate.
class _AccountFacts extends StatelessWidget {
  const _AccountFacts({required this.overview});

  final AccountOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = context.textStyles.statLabel;
    final date = DayMonthFormat.yMMMd(detailLocale(context));
    final account = overview.account;
    final first = overview.firstTransactionDate;
    final imported = overview.lastImportAt;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          l10n.accountDetailIdentity(
            account.institution,
            accountTypeLabel(l10n, account.type),
          ),
          textAlign: TextAlign.end,
          style: style,
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          key: const Key('accountDetailHistory'),
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              first == null
                  ? l10n.accountDetailNoHistory
                  : l10n.accountDetailHistorySince(date.format(first)),
              style: tabularNumberStyle(style),
            ),
            if (first != null && imported != null) ...[
              Text(l10n.accountDetailMetaSeparator, style: style),
              AppLink(
                key: const Key('accountDetailLastImport'),
                label: l10n.accountDetailLastImport(
                  DayMonthFormat.MMMd(
                    detailLocale(context),
                  ).format(imported.toLocal()),
                ),
                onTap: () => context.go(ImportsScreen.path),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
