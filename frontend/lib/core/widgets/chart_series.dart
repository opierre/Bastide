import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'chart_frame.dart';
import 'chart_style.dart';

/// One line series over a [ChartFrame], drawn per `00` §9: where its points
/// fall ([points], [anchors]), how the frame joins them ([frameLine]), and
/// its paint ([paint]). Every line chart builds its series here, so a step
/// or a dash is written once.
///
/// - [ChartSeries.line]: the line / area (or step line) recipe, a 2 px
///   `accent` line over an `accent` 10 % area.
/// - [ChartSeries.second]: the second-series recipe, a 1.5 px `textTertiary`
///   line with no area.
///
/// A `null` value has no point: the path starts at the first value and
/// bridges a `null` between two. The line breaks where the axis does
/// ([ChartAxis.joins]: a month missing on a calendar axis), and so does the
/// area under it.
@immutable
class ChartSeries {
  /// The line / area recipe.
  ///
  /// [step] draws it step-after: flat to the next point, then straight up or
  /// down. A segment touching a point of [dashed] is drawn dashed (a value
  /// declared rather than imported). The area from point [hatchedFrom] on is
  /// hatched rather than filled (a value held flat, not measured). With
  /// [onZero], an area whose values cross zero stands on the zero line and
  /// takes `negative` 10 % below it.
  const ChartSeries.line(
    this.values, {
    this.step = false,
    this.dashed = const {},
    this.hatchedFrom,
    this.onZero = false,
  }) : _second = false;

  /// The second-series recipe: no area, no dash, no hatch.
  const ChartSeries.second(this.values, {this.step = false})
    : dashed = const {},
      hatchedFrom = null,
      onZero = false,
      _second = true;

  /// One value per point of the axis, oldest first.
  final List<num?> values;
  final bool step;
  final Set<int> dashed;
  final int? hatchedFrom;
  final bool onZero;
  final bool _second;

  /// How the frame's hover card reads the line between the [anchors].
  ChartLine get frameLine => step ? ChartLine.step : ChartLine.straight;

  /// Each value's point, `null` where the value is.
  List<Offset?> points(ChartGeometry g) => [
    for (var i = 0; i < values.length; i++)
      if (values[i] case final value?) Offset(g.x(i), g.y(value)) else null,
  ];

  /// Each value's point, for [ChartFrame.anchors]: a series with no `null`
  /// value.
  List<Offset> anchors(ChartGeometry g) => [
    for (var i = 0; i < values.length; i++) Offset(g.x(i), g.y(values[i]!)),
  ];

  /// Paints the area, then the line, in the theme's [colors].
  void paint(Canvas canvas, ChartGeometry g, AppColors colors) {
    final points = this.points(g);
    final runs = _runs(g, points);
    if (_second) {
      final stroke = ChartPaints.stroke(colors.textTertiary)
        ..strokeWidth = AppChart.secondLineStroke;
      for (final run in runs) {
        canvas.drawPath(_path(points, run), stroke);
      }
      return;
    }

    for (final run in runs) {
      _paintArea(canvas, g, colors, points, run);
    }

    // Segment by segment where some are dashed, so the dash follows each
    // point's source; one path per run otherwise.
    final solid = Path();
    final dashedPath = Path();
    for (final run in runs) {
      if (dashed.isEmpty) {
        solid.addPath(_path(points, run), Offset.zero);
        continue;
      }
      for (var k = 1; k < run.length; k++) {
        final segment = _path(points, [run[k - 1], run[k]]);
        if (dashed.contains(run[k - 1]) || dashed.contains(run[k])) {
          dashedPath.addPath(ChartPaints.dashed(segment), Offset.zero);
        } else {
          solid.addPath(segment, Offset.zero);
        }
      }
    }
    canvas.drawPath(solid, ChartPaints.stroke(colors.accent));
    if (dashed.isNotEmpty) {
      // Butt-capped, so a dash ends where the rhythm says.
      canvas.drawPath(dashedPath, dashedStroke(colors.accent));
    }
  }

  /// The stroke of a dashed stretch, shared by the line and its legend.
  static Paint dashedStroke(Color color) =>
      ChartPaints.stroke(color)..strokeCap = StrokeCap.butt;

  /// The indices of each unbroken run of points, a run of one included.
  List<List<int>> _runs(ChartGeometry g, List<Offset?> points) {
    final runs = <List<int>>[];
    int? previous;
    for (var i = 0; i < points.length; i++) {
      if (points[i] == null) continue;
      if (previous != null && _joined(g, previous, i)) {
        runs.last.add(i);
      } else {
        runs.add([i]);
      }
      previous = i;
    }
    return runs;
  }

  /// Whether the axis joins point [from] to point [to] with no gap between.
  static bool _joined(ChartGeometry g, int from, int to) {
    for (var i = from; i < to; i++) {
      if (!g.axis.joins(i)) return false;
    }
    return true;
  }

  /// The line through the points of [run], straight or step-after.
  Path _path(List<Offset?> points, List<int> run) {
    final first = points[run.first]!;
    final path = Path()..moveTo(first.dx, first.dy);
    for (var k = 1; k < run.length; k++) {
      final point = points[run[k]]!;
      if (step) path.lineTo(point.dx, points[run[k - 1]]!.dy);
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  void _paintArea(
    Canvas canvas,
    ChartGeometry g,
    AppColors colors,
    List<Offset?> points,
    List<int> run,
  ) {
    if (run.length < 2) return;
    final plot = g.plot;
    final first = points[run.first]!;
    final last = points[run.last]!;
    final crosses =
        onZero &&
        values.any((v) => v != null && v < 0) &&
        values.any((v) => v != null && v > 0);
    final base = crosses ? g.y(0) : plot.bottom;
    final area = _path(points, run)
      ..lineTo(last.dx, base)
      ..lineTo(first.dx, base)
      ..close();

    final hatchedFrom = this.hatchedFrom;
    if (hatchedFrom != null && hatchedFrom <= run.first) {
      ChartPaints.hatch(canvas, area, colors.accent);
      return;
    }
    if (hatchedFrom != null && hatchedFrom < run.last) {
      final split = g.x(hatchedFrom);
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(plot.left, plot.top, split, plot.bottom))
        ..drawPath(area, ChartPaints.area(colors.accent))
        ..restore();
      ChartPaints.hatch(
        canvas,
        Path.combine(
          PathOperation.intersect,
          area,
          Path()..addRect(Rect.fromLTRB(split, plot.top, plot.right, base)),
        ),
        colors.accent,
      );
      return;
    }

    // Split at its base: `accent` above, `negative` below.
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(plot.left, plot.top, plot.right, base))
      ..drawPath(area, ChartPaints.area(colors.accent))
      ..restore();
    if (crosses) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(plot.left, base, plot.right, plot.bottom))
        ..drawPath(area, ChartPaints.negativeArea(colors))
        ..restore();
    }
  }
}

/// The one dot policy of `00` §9: a 3 px dot on each point while there are
/// at most [AppChart.dotCeiling], and a 4 px one on the current point, on
/// the [marked] one and on the hovered one, each ringed in `bg`.
abstract final class ChartDots {
  /// Paints the dots of [points], in index order.
  ///
  /// Only the points in [only] carry a dot when it is given (a placement's
  /// declarations), and only they count against the ceiling. The current
  /// point is the last of those. [marked] takes a `warning` dot (the charge
  /// the price stepped at); every other dot is [color], `accent` by default.
  /// The hovered point always takes a large dot, in [hoveredColor] when it
  /// carries none of its own.
  static void paint(
    Canvas canvas,
    AppColors colors,
    List<Offset?> points, {
    int? hovered,
    Set<int>? only,
    int? marked,
    Color? color,
    Color? hoveredColor,
  }) {
    final dotted = [
      for (var i = 0; i < points.length; i++)
        if (points[i] != null && (only == null || only.contains(i))) i,
    ];
    final current = dotted.lastOrNull;
    final fill = color ?? colors.accent;
    for (final i in dotted) {
      final large = i == current || i == marked || i == hovered;
      if (!large && dotted.length > AppChart.dotCeiling) continue;
      ChartPaints.dot(
        colors,
        canvas,
        points[i]!,
        large ? AppChart.currentDotRadius : AppChart.pointDotRadius,
        i == marked ? colors.warning : fill,
      );
    }
    if (hovered != null &&
        hovered < points.length &&
        !dotted.contains(hovered)) {
      if (points[hovered] case final point?) {
        ChartPaints.dot(
          colors,
          canvas,
          point,
          AppChart.currentDotRadius,
          hoveredColor ?? fill,
        );
      }
    }
  }
}
