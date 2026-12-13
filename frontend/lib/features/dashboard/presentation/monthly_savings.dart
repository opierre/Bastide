import 'package:flutter/material.dart';

import '../../../core/l10n/formats.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/bar_charts.dart';
import '../../../core/widgets/chart_readout.dart';
import '../../../core/widgets/section_heading.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/dashboard_trends.dart';

/// « Épargne mensuelle » (`docs/design/04-dashboard.md` §3b): what each of the
/// twelve months ending on the selected one put aside, as bars by sign. The
/// heading carries the 12-month average, signed and coloured, with « en
/// moyenne sur 12 mois ». The month in progress, when the window includes it,
/// is hatched.
class MonthlySavings extends StatelessWidget {
  const MonthlySavings({super.key, required this.trends});

  final DashboardTrends trends;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final formats = AppFormats.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final series = trends.savingsSeries;
    final values = [for (final point in series) point.savedMinor];
    // Standalone abbreviations (« déc. », « janv. »): they label an axis.
    final labels = [for (final point in series) formats.monthAxis(point.month)];
    String valueLabel(num minor) =>
        formats.compactMoney(minor, currency: trends.currency);
    final readouts = [
      for (final point in series)
        ChartReadout(
          title: formats.monthTitle(point.month),
          value: formats.money(
            point.savedMinor,
            currency: trends.currency,
            signed: true,
          ),
          valueColor: point.savedMinor < 0
              ? colors.negative
              : point.savedMinor > 0
              ? colors.positive
              : colors.text,
        ),
    ];

    return Column(
      key: const Key('dashboardMonthlySavings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: l10n.dashboardSavingsTrendTitle,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (series.isNotEmpty) ...[
                AmountText(
                  key: const Key('dashboardAverageSaved'),
                  amountMinor: trends.averageSavedMinor,
                  currency: trends.currency,
                  showPositiveSign: true,
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  l10n.dashboardSavingsTrendAverage(trends.monthsCounted),
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: SignedBarChart(
            key: const Key('dashboardSavingsBars'),
            values: values,
            labels: labels,
            provisional: trends.inProgress,
            valueLabel: valueLabel,
            readouts: readouts,
            minStep: 100,
            grow: true,
          ),
        ),
      ],
    );
  }
}
