import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/chart_frame.dart';
import '../../../core/widgets/chart_scale.dart';
import '../../../core/widgets/chart_style.dart';
import '../../../l10n/app_localizations.dart';
import '../application/mortgages_controller.dart';
import 'mortgage_labels.dart';

/// A dashed vertical on the trajectory: today, or the month a loan ends.
@immutable
class TrajectoryAnnotation {
  const TrajectoryAnnotation({
    required this.month,
    required this.label,
    this.isToday = false,
  });

  final DateTime month;
  final String label;

  /// Today's marker is drawn a step brighter than the end markers.
  final bool isToday;

  @override
  bool operator ==(Object other) =>
      other is TrajectoryAnnotation &&
      other.month == month &&
      other.label == label &&
      other.isToday == isToday;

  @override
  int get hashCode => Object.hash(month, label, isToday);
}

/// « Capital restant dû jusqu’au dernier remboursement » (`12-credits.md` §3):
/// the combined outstanding principal of all active loans, month by month to
/// the last instalment, with today and each loan's end annotated. A section,
/// not a card: the heading, then the plot taking the height it is given.
///
/// One series, so no legend (`00` §9). The series is the API's
/// (`outstanding_series`); no schedule is summed here.
class TrajectorySection extends StatelessWidget {
  const TrajectorySection({
    super.key,
    required this.state,
    required this.today,
  });

  final MortgagesState state;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final summary = state.summary;
    final series = summary.outstandingSeries;

    final annotations = <TrajectoryAnnotation>[
      for (final point in series)
        if (point.month.year == today.year && point.month.month == today.month)
          TrajectoryAnnotation(
            month: point.month,
            isToday: true,
            label: l10n.mortgagesChartToday(
              mortgageLongMonthFormat(locale).format(point.month),
              formatAmount(
                amountMinor: point.outstandingMinor,
                currency: summary.currency,
                locale: locale,
              ),
            ),
          ),
      for (final end in summary.loanEnds)
        TrajectoryAnnotation(
          month: end.month,
          label: switch (state.kindOf(end.mortgageId)) {
            final kind? => l10n.mortgagesChartLoanEnd(
              mortgageKindLabel(l10n, kind).toLowerCase(),
            ),
            null => end.label,
          },
        ),
    ];

    return Column(
      key: const Key('trajectorySection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.smPlus),
          child: Text(
            l10n.mortgagesChartTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleSmall,
          ),
        ),
        Expanded(
          child: TrajectoryPlot(
            key: const Key('trajectoryPlot'),
            months: [for (final point in series) point.month],
            values: [for (final point in series) point.outstandingMinor],
            annotations: annotations,
            yLabel: (minor) => NumberFormat.compactSimpleCurrency(
              locale: locale,
              name: summary.currency,
              decimalDigits: 0,
            ).format(minor / 100),
            // The month and what is still owed then: a neutral figure, like
            // every amount on this panel.
            tooltips: [
              for (final point in series)
                TextSpan(
                  children: [
                    TextSpan(
                      text:
                          '${_capitalize(mortgageLongMonthFormat(locale).format(point.month))}\n',
                      style: tabularNumberStyle(textTheme.labelSmall!),
                    ),
                    TextSpan(
                      text: formatAmount(
                        amountMinor: point.outstandingMinor,
                        currency: summary.currency,
                        locale: locale,
                      ),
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

String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

/// The plot itself, through the shared [ChartFrame]: labelled y gridlines
/// on clean ticks from zero (see [ChartScale]), the `accent` area line,
/// five-yearly x labels and the dashed annotations. Not animated: charts
/// appear drawn.
///
/// Its own series on purpose (`12-credits.md` §3): a monthly series runs to
/// the last instalment, far past [AppChart.dotCeiling], so only the annotated
/// months carry a dot (today's full size, each loan end small) and the x axis
/// names every fifth year rather than every month. A band above the plot
/// holds the annotation labels.
///
/// Hovering anywhere over the plot rings the nearest month and names what is
/// still owed then, in the card every chart uses.
class TrajectoryPlot extends StatelessWidget {
  const TrajectoryPlot({
    super.key,
    required this.months,
    required this.values,
    required this.annotations,
    required this.yLabel,
    this.tooltips,
  });

  final List<DateTime> months;
  final List<int> values;
  final List<TrajectoryAnnotation> annotations;
  final String Function(int minor) yLabel;

  /// Hover message per month: same length as [months] when given.
  final List<InlineSpan>? tooltips;

  /// Today's dashed vertical, a step brighter than the end markers.
  static Color todayColor(AppColors colors) => colors.textTertiary;

  /// A loan end's dashed vertical.
  static Color endColor(AppColors colors) => colors.lineStrong;

  /// A loan end's label; today's is `text` (`12-credits.md` §3).
  static Color endLabelColor(AppColors colors) => colors.textTertiary;

  /// The band above the plot that holds the annotation labels.
  static const _topBand = 20.0;

  /// Gap between an annotation's vertical and its label.
  static const _annotationLabelGap = 6.0;

  @override
  Widget build(BuildContext context) {
    final axis = ChartAxis.months(months);
    final labelStyle = ChartPaints.painted(
      context,
      ChartPaints.labelStyle(context),
    );
    final textDirection = Directionality.of(context);

    return ChartFrame(
      axis: axis,
      axisLabels: ChartAxisLabels.ticks([
        if (months.isNotEmpty)
          for (var year = months.first.year; year <= months.last.year; year++)
            if (year % 5 == 0 &&
                (year > months.first.year || months.first.month == 1))
              ChartTick(at: axis.at(DateTime(year)), label: '$year'),
      ]),
      // From zero, the debt's floor, to a clean tick past the peak:
      // « 0 · 100 k€ · 200 k€ · 300 k€ » for a 255 000 € peak. Minor units,
      // so no gridline on cents.
      scale: ChartScale.of([0, ...values], intervals: 3, minStep: 100),
      valueLabel: (value) => yLabel(value.round()),
      plotInsets: const EdgeInsets.only(
        top: _topBand,
        right: AppChart.dotReach,
      ),
      hover: ChartHover.nearest,
      line: ChartLine.straight,
      tooltips: tooltips,
      slotKeyPrefix: 'trajectorySlot',
      tooltipKey: const Key('trajectoryTooltip'),
      anchors: _points,
      paintSeries: (canvas, g, colors, hovered) {
        if (months.length < 2) return;
        final plot = g.plot;
        final points = _points(g);
        final line = Path()..addPolygon(points, false);
        final area = Path.from(line)
          ..lineTo(points.last.dx, plot.bottom)
          ..lineTo(points.first.dx, plot.bottom)
          ..close();
        canvas.drawPath(area, ChartPaints.area(colors.accent));
        canvas.drawPath(line, ChartPaints.stroke(colors.accent));

        for (final annotation in annotations) {
          final index = months.indexWhere(
            (month) =>
                month.year == annotation.month.year &&
                month.month == annotation.month.month,
          );
          if (index < 0) continue;
          final point = points[index];
          final color = annotation.isToday
              ? todayColor(colors)
              : endColor(colors);

          ChartPaints.baseline(
            colors,
            canvas,
            Offset(point.dx, plot.top),
            Offset(point.dx, plot.bottom),
            color: color,
          );
          // Today is this chart's current point; a loan end is an ordinary
          // one.
          ChartPaints.dot(
            colors,
            canvas,
            point,
            annotation.isToday
                ? AppChart.currentDotRadius
                : AppChart.pointDotRadius,
            colors.accent,
          );

          final label = TextPainter(
            text: TextSpan(
              text: annotation.label,
              style: labelStyle.copyWith(
                color: annotation.isToday ? colors.text : endLabelColor(colors),
              ),
            ),
            textDirection: textDirection,
          )..layout();
          // Set right of its line, or left of it when that would run off the
          // plot.
          final x = point.dx + _annotationLabelGap + label.width > plot.right
              ? point.dx - _annotationLabelGap - label.width
              : point.dx + _annotationLabelGap;
          // Today's label sits in the band above the plot; an end's a row
          // lower, inside it, so the two never collide when the months are
          // close.
          final y = annotation.isToday
              ? plot.top - label.height
              : plot.top + _annotationLabelGap;
          label.paint(canvas, Offset(x, y));
          label.dispose();
        }

        if (hovered case final hovered? when hovered < points.length) {
          ChartPaints.dot(
            colors,
            canvas,
            points[hovered],
            AppChart.currentDotRadius,
            colors.accent,
          );
        }
      },
    );
  }

  /// Each month's point.
  List<Offset> _points(ChartGeometry g) => [
    for (var i = 0; i < months.length; i++) Offset(g.x(i), g.y(values[i])),
  ];
}
