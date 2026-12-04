import 'package:flutter/material.dart';

import 'chart_frame.dart';
import 'chart_readout.dart';
import 'chart_series.dart';

/// The line / area of `docs/design/00-design-system.md` §9 (balances, net
/// worth, a loan's trajectory): a 2 px `accent` line with round joins over an
/// `accent` 10 % area; a 4 px dot ringed in `bg` on the last point and on the
/// hovered one; a 3 px dot per point while there are at most 24.
///
/// When the series crosses zero the frame draws the zero line, the area
/// stands on it, and the part below it takes `negative` at 10 %.
class LineAreaChart extends StatelessWidget {
  const LineAreaChart({
    super.key,
    required this.values,
    required this.labels,
    this.valueLabel,
    this.readouts,
    this.minStep = 1,
  });

  /// One value per period, oldest first.
  final List<num> values;
  final List<String> labels;
  final String Function(num value)? valueLabel;
  final List<ChartReadout>? readouts;
  final num minStep;

  @override
  Widget build(BuildContext context) {
    final series = ChartSeries.line(values, onZero: true);

    return ChartFrame(
      scaleValues: values,
      axis: ChartAxis.periods(labels.length),
      axisLabels: ChartAxisLabels.slots(labels),
      valueLabel: valueLabel,
      readouts: readouts,
      minStep: minStep,
      line: series.frameLine,
      hover: ChartHover.nearest,
      slotKeyPrefix: 'lineAreaSlot',
      tooltipKey: const Key('lineAreaTooltip'),
      anchors: series.anchors,
      paintSeries: (canvas, g, colors, hovered) {
        series.paint(canvas, g, colors);
        ChartDots.paint(canvas, colors, series.points(g), hovered: hovered);
      },
    );
  }
}
