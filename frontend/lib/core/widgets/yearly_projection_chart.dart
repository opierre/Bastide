import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'amount_text.dart';
import 'chart_frame.dart';
import 'chart_scale.dart';
import 'note_line.dart';
import 'section_heading.dart';

/// One calendar year of a loan's schedule as the engine splits it: what the
/// projection stacks. Each feature maps its own API rows onto it.
typedef ProjectionYear = ({int year, int capitalMinor, int interestMinor});

/// « Projection annuelle » (`14-simulateur.md` §Reading pane, 5; the loan
/// form's reading pane in `12-credits.md`): one stacked bar per year, capital
/// in `accent` at the base and interest in `textTertiary` above it, with the
/// legend on the heading line.
///
/// Yearly, never monthly: 300 bars at this width is noise. The split is the
/// API's yearly rows; nothing is summed out of a schedule here. Before
/// anything can be computed ([years] `null` or empty) the block keeps its
/// place and carries [emptyText] as a note.
class YearlyProjection extends StatelessWidget {
  const YearlyProjection({
    super.key,
    required this.years,
    required this.currency,
    required this.emptyText,
  });

  final List<ProjectionYear>? years;
  final String currency;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final years = this.years;

    String money(int minor) =>
        formatAmount(amountMinor: minor, currency: currency, locale: locale);

    return Column(
      key: const Key('projection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: l10n.simulatorChartTitle,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _LegendItem(
                label: l10n.simulatorChartCapital,
                color: context.colors.accent,
              ),
              const SizedBox(width: AppSpacing.smPlus),
              _LegendItem(
                label: l10n.simulatorChartInterest,
                color: context.colors.textTertiary,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: years == null || years.isEmpty
              ? Align(
                  alignment: AlignmentDirectional.topStart,
                  child: NoteLine(
                    key: const Key('projectionEmpty'),
                    text: emptyText,
                  ),
                )
              : YearlyProjectionPlot(
                  key: const Key('projectionPlot'),
                  years: [for (final row in years) row.year],
                  capital: [for (final row in years) row.capitalMinor],
                  interest: [for (final row in years) row.interestMinor],
                  yLabel: (minor) => NumberFormat.compactSimpleCurrency(
                    locale: locale,
                    name: currency,
                    decimalDigits: 0,
                  ).format(minor / 100),
                  // The year, then its two API figures: neutral, like every
                  // loan amount.
                  tooltips: [
                    for (final row in years)
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${row.year}\n',
                            style: tabularNumberStyle(textTheme.labelSmall!),
                          ),
                          TextSpan(
                            text:
                                '${l10n.simulatorChartTooltipCapital(money(row.capitalMinor))}\n'
                                '${l10n.simulatorChartTooltipInterest(money(row.interestMinor))}',
                            style: tabularNumberStyle(textTheme.bodySmall!),
                          ),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// A legend entry as a category label (`00` §9): an 8 px square dot, radius
/// 2, in the series colour, and the name 12 `textSecondary`.
class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.label, required this.color});

  final String label;
  final Color color;

  static const _dot = 8.0;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: _dot,
          height: _dot,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadii.bar),
          ),
        ),
        const SizedBox(width: AppSpacing.xsPlus),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.colors.textSecondary),
        ),
      ],
    );
  }
}

/// The StackedBars plot, through the shared [ChartFrame]: labelled y
/// gridlines on clean ticks from zero (see [ChartScale]), a bar per year,
/// x labels every fourth year and the last, and the chart card on hover over
/// a year's whole column. Not animated: charts appear drawn.
class YearlyProjectionPlot extends StatelessWidget {
  const YearlyProjectionPlot({
    super.key,
    required this.years,
    required this.capital,
    required this.interest,
    required this.yLabel,
    this.tooltips,
  });

  final List<int> years;
  final List<int> capital;
  final List<int> interest;
  final String Function(int minor) yLabel;

  /// Hover message per year: same length as [years] when given.
  final List<InlineSpan>? tooltips;

  static const _maxBarWidth = AppSimulator.projectionBarMaxWidth;

  @override
  Widget build(BuildContext context) {
    final axis = ChartAxis.periods(years.length);
    final last = years.length - 1;

    return ChartFrame(
      axis: axis,
      // Every fourth year and the last, dropping a fourth-year label that
      // would crowd the last one.
      axisLabels: ChartAxisLabels.ticks([
        for (var i = 0; i < years.length; i++)
          if (i == last || (i % 4 == 0 && last - i >= 2))
            ChartTick(at: axis.positions[i], label: '${years[i]}'),
      ]),
      // From zero to a clean tick past the tallest year. A bar's height is
      // the two API figures laid end to end: geometry for the scale, not a
      // figure the panel prints. Minor units, so no gridline on cents.
      scale: ChartScale.of(
        [0, for (var i = 0; i < capital.length; i++) capital[i] + interest[i]],
        intervals: 2,
        minStep: 100,
      ),
      valueLabel: (value) => yLabel(value.round()),
      // A little below the top, so the top label isn't clipped.
      plotInsets: const EdgeInsets.only(top: AppSpacing.sm),
      tooltips: tooltips,
      slotKeyPrefix: 'projectionSlot',
      tooltipKey: const Key('projectionTooltip'),
      marks: _bars,
      anchors: (g) => [for (final bar in _bars(g)) bar.topCenter],
      paintSeries: (canvas, g, colors, hovered) {
        final plot = g.plot;
        double heightOf(int value) => plot.bottom - g.y(value);
        final width = _barWidth(g);
        const radius = Radius.circular(AppChart.stackRadius);

        for (var index = 0; index < years.length; index++) {
          final left = g.x(index) - width / 2;
          final capitalHeight = heightOf(capital[index]);
          final interestHeight = heightOf(interest[index]);

          if (capitalHeight > 0) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  left,
                  plot.bottom - capitalHeight,
                  width,
                  capitalHeight,
                ),
                radius,
              ),
              Paint()..color = colors.accent,
            );
          }
          if (interestHeight > 0) {
            final bottom = plot.bottom - capitalHeight - AppChart.stackGap;
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  left,
                  bottom - interestHeight,
                  width,
                  interestHeight,
                ),
                radius,
              ),
              Paint()..color = colors.textTertiary,
            );
          }
        }
      },
    );
  }

  double _barWidth(ChartGeometry g) => math.min(_maxBarWidth, g.slot * 0.62);

  /// Each year's whole stacked bar, gap included.
  List<Rect> _bars(ChartGeometry g) {
    final width = _barWidth(g);
    return [
      for (var i = 0; i < years.length; i++)
        Rect.fromLTRB(
          g.x(i) - width / 2,
          interest[i] > 0
              ? g.y(capital[i] + interest[i]) - AppChart.stackGap
              : g.y(capital[i] + interest[i]),
          g.x(i) + width / 2,
          g.plot.bottom,
        ),
    ];
  }
}
