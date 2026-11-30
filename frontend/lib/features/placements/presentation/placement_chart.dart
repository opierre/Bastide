import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/chart_frame.dart';
import '../../../core/widgets/chart_scale.dart';
import '../../../core/widgets/chart_style.dart';
import '../domain/placement_timeline.dart';

/// The inspector chart of `17-placements.md` §Inspector 5: the declared
/// value as a line over its area, one dot per declaration; net payments as
/// the second series, a 1.5 px `textTertiary` step line (`00` §9).
///
/// Between two declarations the value is held flat, so the line steps and
/// the area under it is hatched: only the dots are facts.
///
/// Time runs to scale ([ChartAxis.time]): declarations come at whatever
/// dates the user copied them, so equal periods would space a three-year gap
/// like a three-day one. The frame (gutter, gridlines, labels, hover card) is
/// the shared one; hovering picks the nearest point, as on every line.
class PlacementChart extends StatelessWidget {
  const PlacementChart({
    super.key,
    required this.points,
    required this.valueLabel,
    required this.tooltipFor,
    required this.semanticLabel,
  });

  /// Oldest first; see [placementTimeline].
  final List<TimelinePoint> points;

  /// Formats a value for the left axis.
  final String Function(num value) valueLabel;

  /// The hover card of one point.
  final InlineSpan Function(TimelinePoint point) tooltipFor;

  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final axis = ChartAxis.time([for (final point in points) point.date]);

    return Semantics(
      label: semanticLabel,
      child: ChartFrame(
        axis: axis,
        axisLabels: ChartAxisLabels.ticks([
          if (points.isNotEmpty)
            for (final tick in _timeTicks(
              points.first.date,
              points.last.date,
              locale,
            ))
              ChartTick(at: axis.at(tick.date), label: tick.label),
        ], layout: ChartTickLayout.spaced),
        scale: ChartScale.of(
          [
            for (final point in points) ...[
              point.netPaymentsMinor,
              ?point.valueMinor,
            ],
          ],
          intervals: 4,
          minStep: 100,
        ),
        valueLabel: valueLabel,
        // The last point's dot stays inside the chart.
        plotInsets: const EdgeInsets.fromLTRB(
          0,
          AppChart.dotReach,
          AppChart.dotReach,
          AppChart.dotReach,
        ),
        hover: ChartHover.nearest,
        line: ChartLine.straight,
        tooltips: [for (final point in points) tooltipFor(point)],
        slotKeyPrefix: 'placementSlot',
        tooltipKey: const Key('placementChartTooltip'),
        anchors: (g) => _anchors(g, points),
        paintSeries: (canvas, g, colors, hovered) =>
            _paintSeries(canvas, g, colors, hovered, points),
      ),
    );
  }
}

/// One labelled date on the time axis.
typedef _TimeTick = ({DateTime date, String label});

/// Years past two years of history, quarters past three months, months
/// below that.
List<_TimeTick> _timeTicks(DateTime start, DateTime end, String locale) {
  final days = end.difference(start).inDays;
  final ticks = <_TimeTick>[];
  if (days >= 730) {
    for (var year = start.year + 1; year <= end.year; year++) {
      ticks.add((date: DateTime(year), label: '$year'));
    }
  } else {
    final step = days >= 90 ? 3 : 1;
    final format = DateFormat('MMM yy', locale);
    var cursor = DateTime(start.year, start.month + 1);
    while (!cursor.isAfter(end)) {
      if ((cursor.month - 1) % step == 0) {
        ticks.add((date: cursor, label: format.format(cursor)));
      }
      cursor = DateTime(cursor.year, cursor.month + 1);
    }
  }
  return ticks;
}

/// Each point where the hover card keeps clear: its value, or its net
/// payments before the first declaration.
List<Offset> _anchors(ChartGeometry g, List<TimelinePoint> points) => [
  for (var i = 0; i < points.length; i++)
    Offset(g.x(i), g.y(points[i].valueMinor ?? points[i].netPaymentsMinor)),
];

/// The step-after path through [values] (null breaks nothing: the path
/// starts at the first non-null one).
Path _step(ChartGeometry g, List<int?> values) {
  final path = Path();
  int? previous;
  for (var i = 0; i < values.length; i++) {
    final value = values[i];
    if (value == null) continue;
    final px = g.x(i);
    if (previous == null) {
      path.moveTo(px, g.y(value));
    } else {
      path
        ..lineTo(px, g.y(previous))
        ..lineTo(px, g.y(value));
    }
    previous = value;
  }
  return path;
}

void _paintSeries(
  Canvas canvas,
  ChartGeometry g,
  AppColors colors,
  int? hovered,
  List<TimelinePoint> points,
) {
  if (points.isEmpty) return;
  final plot = g.plot;

  canvas.drawPath(
    _step(g, [for (final point in points) point.netPaymentsMinor]),
    ChartPaints.stroke(colors.textTertiary)
      ..strokeWidth = AppChart.secondLineStroke,
  );

  final values = [for (final point in points) point.valueMinor];
  final first = values.indexWhere((value) => value != null);
  if (first != -1) {
    final line = _step(g, values);
    if (first < points.length - 1) {
      // Held flat between declarations: hatched, not filled.
      final area = Path.from(line)
        ..lineTo(g.x(points.length - 1), plot.bottom)
        ..lineTo(g.x(first), plot.bottom)
        ..close();
      ChartPaints.hatch(canvas, area, colors.accent);
    }
    canvas.drawPath(line, ChartPaints.stroke(colors.accent));
  }

  final declared = [
    for (var i = 0; i < points.length; i++)
      if (points[i].declared) i,
  ];
  final lastDeclared = declared.lastOrNull;
  for (final i in declared) {
    final large = i == lastDeclared || i == hovered;
    if (!large && declared.length > AppChart.dotCeiling) continue;
    ChartPaints.dot(
      colors,
      canvas,
      Offset(g.x(i), g.y(points[i].valueMinor!)),
      large ? AppChart.currentDotRadius : AppChart.pointDotRadius,
      colors.accent,
    );
  }
  if (hovered != null && hovered < points.length && !points[hovered].declared) {
    final point = points[hovered];
    ChartPaints.dot(
      colors,
      canvas,
      _anchors(g, points)[hovered],
      AppChart.currentDotRadius,
      point.valueMinor == null ? colors.textTertiary : colors.accent,
    );
  }
}
