import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/widgets/chart_frame.dart';
import '../../../core/widgets/chart_readout.dart';
import '../../../core/widgets/chart_scale.dart';
import '../../../core/widgets/chart_series.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/recurring_series.dart';
import 'recurring_labels.dart';

/// What a series has cost over time, drawn rather than listed.
///
/// A price column answers "what did I pay in March"; the question the detail
/// screen is actually asked is "is this getting more expensive", and a shape
/// answers that in one glance where a stack of near-identical amounts does not.
///
/// Drawn as a **step**, not a slope: a subscription costs the same every month
/// until the day it doesn't. Interpolating between two charges would draw a
/// price the user was never billed, which on a screen whose job is to be
/// trusted evidence is worse than a blunter line.
///
/// The literal amounts are not lost: the extremes are labelled on the value
/// axis, every charge is dated under the plot ([ChartTickLayout.dense]), and
/// every charge names its date and amount on hover, in the card every chart
/// uses (see [ChartFrame]).
class PriceHistoryChart extends StatelessWidget {
  const PriceHistoryChart({
    super.key,
    required this.series,
    required this.occurrences,
  });

  final RecurringSeries series;

  /// Charges as the detail holds them, newest first. Reversed here so the
  /// curve reads left to right in time.
  final List<SeriesOccurrence> occurrences;

  /// The chart's height in the series detail (`docs/design/10` §3): tall
  /// enough that a one-cent step is still a visible tread.
  static const height = 184.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final points = occurrences.reversed.toList();
    // Unsigned: the chart plots what the subscription costs, not a movement on
    // the ledger, so the line climbs when the price climbs.
    final values = [for (final point in points) point.amountMinor.abs()];
    // Step-after: the price holds at its level until the next charge, then
    // jumps. The vertical is the price change, drawn as the discontinuity it
    // actually is.
    final line = ChartSeries.line(values, step: true);
    final stepIndex = _stepIndex(points);
    final format = seriesAxisDateFormat(locale, [
      for (final point in points) point.bookedDate,
    ]);
    final axis = ChartAxis.spread(points.length);

    return ChartFrame(
      axis: axis,
      axisLabels: ChartAxisLabels.ticks([
        for (var i = 0; i < points.length; i++)
          ChartTick(at: axis.positions[i], label: format(points[i].bookedDate)),
      ], layout: ChartTickLayout.dense),
      scale: _scale(values),
      valueLabel: (value) => AppFormats.forLocale(
        locale,
      ).money(value.round(), currency: series.currency),
      // The latest charge's dot sits inside the chart rather than spilling
      // into the card's padding; the gridlines still run to the edge.
      plotInsets: const EdgeInsets.fromLTRB(
        0,
        AppChart.dotReach,
        AppChart.dotReach,
        AppChart.dotReach,
      ),
      hover: ChartHover.nearest,
      line: line.frameLine,
      readouts: [
        for (var i = 0; i < points.length; i++)
          _readout(context, l10n, locale, points[i], isStep: i == stepIndex),
      ],
      slotKeyPrefix: 'seriesPriceSlot',
      tooltipKey: const Key('seriesPriceTooltip'),
      anchors: line.anchors,
      paintSeries: (canvas, g, colors, hovered) =>
          _paintSeries(canvas, g, colors, hovered, line, stepIndex),
    );
  }

  /// The cheapest and the dearest charge as the value axis's two gridlines,
  /// or the single price when it never moved. Two ticks rather than an even
  /// scale: the figures that matter here are the prices actually paid, not
  /// round intermediate ones nobody was billed.
  static ChartScale _scale(List<int> values) {
    if (values.isEmpty) return const ChartScale.fixed(0, 1, []);
    final min = values.reduce(math.min).toDouble();
    final max = values.reduce(math.max).toDouble();
    final span = max - min;
    // Headroom, so the extremes sit inside the plot rather than against its
    // edges. A price that never moved has no span to scale against; the
    // padding is then symmetric around it and the flat line lands mid-plot,
    // which is the honest drawing of "this never changed".
    final pad = span == 0 ? math.max(max.abs() * 0.2, 1) : span * 0.35;
    return ChartScale.fixed(min - pad, max + pad, [
      max,
      // One figure, not a range, for a price that never moved: printing it
      // twice would invent a spread the series doesn't have.
      if (max != min) min,
    ]);
  }

  /// The charge the recorded price change landed on, or `null` when there was
  /// none: the point the curve steps at.
  int? _stepIndex(List<SeriesOccurrence> points) {
    final changedAt = series.priceChangedAt;
    if (changedAt == null || series.previousAmountMinor == null) return null;
    final index = points.indexWhere(
      (point) =>
          point.bookedDate.year == changedAt.year &&
          point.bookedDate.month == changedAt.month &&
          point.bookedDate.day == changedAt.day,
    );
    return index == -1 ? null : index;
  }

  /// The charge's date over its signed, colorized amount, and on the charge
  /// that stepped, the change in amber.
  ChartReadout _readout(
    BuildContext context,
    AppLocalizations l10n,
    String locale,
    SeriesOccurrence occurrence, {
    required bool isStep,
  }) {
    final formats = AppFormats.forLocale(locale);
    final previous = series.previousAmountMinor;
    return ChartReadout(
      title: seriesDateFormat(locale).format(occurrence.bookedDate),
      // Signed and colorized here, unlike the axis: the card names the
      // transaction itself, money that actually left the account.
      value: formats.money(
        occurrence.amountMinor,
        currency: occurrence.currency,
      ),
      valueColor: occurrence.amountMinor < 0
          ? context.colors.negative
          : context.colors.positive,
      note: isStep && previous != null
          ? l10n.subscriptionDetailChange(
              formats.money(previous.abs(), currency: series.currency),
              formats.money(
                series.expectedAmountMinor.abs(),
                currency: series.currency,
              ),
            )
          : null,
      noteColor: context.colors.warning,
    );
  }
}

/// The step line itself, in the shared curve style ([AppChart]): the stroke,
/// area and dots every line chart draws with, so the subscription's history
/// reads as one family with the rest.
void _paintSeries(
  Canvas canvas,
  ChartGeometry g,
  AppColors colors,
  int? hovered,
  ChartSeries series,
  int? stepIndex,
) {
  if (series.values.isEmpty) return;
  final rect = g.plot;
  final points = series.anchors(g);
  series.paint(canvas, g, colors);

  final step = stepIndex != null && stepIndex < points.length
      ? stepIndex
      : null;

  // The charge the price stepped at gets a guide from plot top to bottom,
  // under the dots, in the same amber the increase banner and the list's pill
  // use: the one point on the line the user is being asked to look at.
  if (step != null) {
    canvas.drawLine(
      Offset(points[step].dx, rect.top),
      Offset(points[step].dx, rect.bottom),
      Paint()
        ..color = colors.warning.withValues(alpha: AppChart.changeGuideAlpha)
        ..strokeWidth = AppChart.gridStroke,
    );
  }

  ChartDots.paint(canvas, colors, points, hovered: hovered, marked: step);
}
