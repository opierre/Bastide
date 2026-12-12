import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../../core/clock/clock_provider.dart';
import '../../../../core/l10n/date_display.dart';
import '../../../../core/l10n/formats.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_segmented.dart';
import '../../../../core/widgets/bar_charts.dart';
import '../../../../core/widgets/chart_readout.dart';
import '../../../../core/widgets/line_area_chart.dart';
import '../../../../core/widgets/note_line.dart';
import '../../../../core/widgets/section_heading.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/account_detail_controller.dart';
import '../../domain/account_overview.dart';
import 'layout.dart';

// ── 2. Balance chart, or a card's cycles ────────────────────────────────────

/// The month-end balance chart, or a card's settlement cycles.
class DetailChartBlock extends ConsumerWidget {
  const DetailChartBlock({super.key, required this.overview});

  final AccountOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final accountId = overview.account.id;
    final settlement = overview.settlement;
    final hasData = settlement == null
        ? overview.hasChartHistory
        : settlement.cycles.isNotEmpty;

    return Column(
      key: const Key('accountDetailChart'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: settlement == null
              ? l10n.accountDetailBalanceChartTitle
              : l10n.accountDetailCyclesChartTitle,
          trailing: hasData
              ? AppSegmented<BalanceRange>(
                  segments: [
                    AppSegment(
                      key: const Key('accountDetailRange-six'),
                      value: BalanceRange.sixMonths,
                      label: l10n.accountDetailRangeSixMonths,
                    ),
                    AppSegment(
                      key: const Key('accountDetailRange-twelve'),
                      value: BalanceRange.twelveMonths,
                      label: l10n.accountDetailRangeTwelveMonths,
                    ),
                    AppSegment(
                      key: const Key('accountDetailRange-all'),
                      value: BalanceRange.all,
                      label: l10n.accountDetailRangeAll,
                    ),
                  ],
                  value: ref.watch(balanceRangeControllerProvider(accountId)),
                  onChanged: ref
                      .read(balanceRangeControllerProvider(accountId).notifier)
                      .select,
                )
              : null,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (!hasData)
          const _ChartEmpty()
        else ...[
          SizedBox(
            height: detailChartHeight,
            child: settlement == null
                ? _BalanceChart(
                    accountId: accountId,
                    currency: overview.account.currency,
                    history: overview.balanceHistory,
                  )
                : _CycleChart(
                    accountId: accountId,
                    settlement: settlement,
                    currency: overview.account.currency,
                  ),
          ),
          // Said only when true; never a sentence about a decline.
          if (settlement == null && overview.period.isOnStreak) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.accountDetailRisingStreak(
                overview.period.consecutiveRisingMonths,
              ),
              key: const Key('accountDetailStreak'),
              style: context.textStyles.statLabel,
            ),
          ],
        ],
      ],
    );
  }
}

String Function(num) _compactMoney(BuildContext context, String currency) {
  final formats = AppFormats.of(context);
  return (minor) => formats.compactMoney(minor, currency: currency);
}

/// Past a year the axis labels every other period, anchored on the latest,
/// so it never crowds.
String _axisLabel(int index, int count, String label) =>
    count > 12 && (count - 1 - index).isOdd ? '' : label;

class _BalanceChart extends ConsumerWidget {
  const _BalanceChart({
    required this.accountId,
    required this.currency,
    required this.history,
  });

  final String accountId;
  final String currency;
  final List<BalancePoint> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final formats = AppFormats.of(context);
    final points = ref.watch(visibleBalanceHistoryProvider(accountId));
    // The first visible point's predecessor sits outside the range, but its
    // change is still real; only the very first month has none.
    final offset = history.length - points.length;

    ChartReadout readout(int i) {
      final delta = offset + i == 0
          ? null
          : points[i].balanceMinor - history[offset + i - 1].balanceMinor;
      return ChartReadout(
        title: formats.monthYear(points[i].monthEnd),
        value: formats.money(points[i].balanceMinor, currency: currency),
        note: delta == null
            ? l10n.accountDetailTooltipFirstMonth
            : l10n.accountDetailTooltipDelta(
                formats.money(delta, currency: currency, signed: true),
              ),
        noteColor: switch (delta) {
          null || 0 => colors.textSecondary,
          > 0 => colors.positive,
          _ => colors.negative,
        },
      );
    }

    return LineAreaChart(
      key: const Key('accountDetailBalanceChart'),
      // Minor units: no gridline on cents.
      minStep: 100,
      values: [for (final point in points) point.balanceMinor],
      labels: [
        for (var i = 0; i < points.length; i++)
          _axisLabel(i, points.length, formats.monthAxis(points[i].monthEnd)),
      ],
      valueLabel: _compactMoney(context, currency),
      readouts: [for (var i = 0; i < points.length; i++) readout(i)],
    );
  }
}

class _CycleChart extends ConsumerWidget {
  const _CycleChart({
    required this.accountId,
    required this.settlement,
    required this.currency,
  });

  final String accountId;
  final CardSettlement settlement;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final formats = AppFormats.of(context);
    final cycles = ref
        .watch(balanceRangeControllerProvider(accountId))
        .slice(settlement.cycles);
    final day = DayMonthFormat.yMMMd(formats.locale);
    // The open cycle is labelled by the month it will be debited in, else
    // the month after the last settlement.
    String label(SettlementCycle cycle) => formats.monthAxis(
      cycle.settledOn ?? settlement.nextDebitDate ?? ref.watch(clockProvider)(),
    );

    return SignedBarChart(
      key: const Key('accountDetailCycleChart'),
      minStep: 100,
      values: [for (final cycle in cycles) cycle.amountMinor],
      labels: [
        for (var i = 0; i < cycles.length; i++)
          _axisLabel(i, cycles.length, label(cycles[i])),
      ],
      // The cycle still open is not yet a fact: hatched.
      provisional: {
        for (var i = 0; i < cycles.length; i++)
          if (cycles[i].inProgress) i,
      },
      valueLabel: _compactMoney(context, currency),
      readouts: [
        for (final cycle in cycles)
          ChartReadout(
            title: cycle.settledOn == null
                ? l10n.accountDetailCycleOpen
                : l10n.accountDetailCycleSettledOn(
                    day.format(cycle.settledOn!),
                  ),
            value: formats.money(cycle.amountMinor, currency: currency),
            valueColor: colors.negative,
          ),
      ],
    );
  }
}

/// Less than two months of history: a note saying when the chart appears,
/// and the way to get there.
class _ChartEmpty extends StatelessWidget {
  const _ChartEmpty();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      key: const Key('accountDetailChartEmpty'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NoteLine(text: l10n.accountDetailChartEmpty),
        const SizedBox(height: AppSpacing.smPlus),
        AppButton(
          key: const Key('accountDetailImportCta'),
          label: l10n.accountDetailImportCta,
          icon: FluentIcons.arrow_download_16_regular,
          onPressed: () => context.go(AppRoutes.imports),
        ),
      ],
    );
  }
}
