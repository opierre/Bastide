import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'chart_readout.dart';
import 'chart_scale.dart';
import 'chart_style.dart';
import 'chart_tooltip.dart';

/// Where a chart's points fall along its plot, as a share of the plot's
/// width (0 at its left edge, 1 at its right one).
///
/// Equal periods sit at the centre of equal slots, so a mark stands over its
/// own label. The other kinds run to scale from the first point, on the
/// plot's left edge, to the last, on its right one: months on the calendar
/// (a month missing between two leaves a gap), moments to the minute, or
/// points evenly spread.
@immutable
class ChartAxis {
  const ChartAxis._(this.positions, {this.dateShare, this.joined});

  /// [count] equal periods, each at the centre of its slot.
  factory ChartAxis.periods(int count) =>
      ChartAxis._([for (var i = 0; i < count; i++) (i + 0.5) / count]);

  /// [count] points spread evenly from the plot's left edge to its right
  /// one; a single point sits in the middle.
  factory ChartAxis.spread(int count) => ChartAxis._([
    for (var i = 0; i < count; i++) count < 2 ? 0.5 : i / (count - 1),
  ]);

  /// Whole months on the calendar, oldest first. The line breaks where a
  /// month is missing: see [joins].
  factory ChartAxis.months(List<DateTime> months) {
    if (months.isEmpty) return const ChartAxis._([]);
    int index(DateTime month) => month.year * 12 + month.month - 1;
    final first = index(months.first);
    final span = index(months.last) - first;
    double share(DateTime date) =>
        span == 0 ? 0.5 : (index(date) - first) / span;
    final indices = [for (final month in months) index(month)];
    return ChartAxis._(
      [for (final month in months) share(month)],
      dateShare: share,
      joined: (i) => indices[i + 1] - indices[i] == 1,
    );
  }

  /// Moments to scale, oldest first: a three-year gap spans three years.
  factory ChartAxis.time(List<DateTime> moments) {
    if (moments.isEmpty) return const ChartAxis._([]);
    final start = moments.first;
    final span = moments.last.difference(start).inMinutes;
    double share(DateTime date) =>
        span <= 0 ? 0.5 : date.difference(start).inMinutes / span;
    return ChartAxis._([
      for (final moment in moments) share(moment),
    ], dateShare: share);
  }

  /// Each point's share of the plot's width.
  final List<double> positions;

  /// Where a date falls on a calendar axis; `null` on the others.
  final double Function(DateTime date)? dateShare;

  /// Whether point `i` and the next are neighbours; all are when `null`.
  final bool Function(int index)? joined;

  int get count => positions.length;

  /// Where [date] falls, as a share of the plot's width, on a calendar axis
  /// ([ChartAxis.months] or [ChartAxis.time]).
  double at(DateTime date) {
    final share = dateShare;
    if (share == null) {
      throw StateError('Only a calendar axis places a date.');
    }
    return share(date);
  }

  /// Whether point [index] and the next one are neighbours, so a line joins
  /// them: always, except across a missing month.
  bool joins(int index) => joined?.call(index) ?? true;
}

/// Where a chart's points and values fall inside its plot.
@immutable
class ChartGeometry {
  const ChartGeometry({
    required this.plot,
    required this.scale,
    required this.axis,
  });

  final Rect plot;
  final ChartScale scale;
  final ChartAxis axis;

  int get count => axis.count;

  /// The width of one period on a [ChartAxis.periods] axis.
  double get slot => count == 0 ? plot.width : plot.width / count;

  /// The horizontal position of point [index].
  double x(int index) => xAt(axis.positions[index]);

  /// The horizontal position of a [share] of the plot's width.
  double xAt(double share) => plot.left + plot.width * share;

  /// Where [value] is drawn.
  double y(num value) => scale.y(value, plot);

  /// The point nearest to [dx] along the axis, or `null` when there is none.
  int? nearest(double dx) {
    int? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < count; i++) {
      final distance = (x(i) - dx).abs();
      if (distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    return best;
  }

  /// The stretch of x nearer to point [index] than to any other: its
  /// column, from [left] for the first point to [right] for the last.
  (double, double) column(
    int index, {
    required double left,
    required double right,
  }) {
    final start = index == 0 ? left : (x(index - 1) + x(index)) / 2;
    final end = index == count - 1 ? right : (x(index) + x(index + 1)) / 2;
    return (start, math.max(start, end));
  }
}

/// Paints one chart's series over the shared frame.
typedef ChartSeriesPainter =
    void Function(
      Canvas canvas,
      ChartGeometry geometry,
      AppColors colors,
      int? hovered,
    );

/// What the pointer picks on a chart.
enum ChartHover {
  /// The period whose column is under the pointer, over the plot only: bars.
  column,

  /// The point nearest to the pointer along the axis, anywhere across the
  /// chart: lines.
  nearest,
}

/// How a chart joins its [ChartFrame.anchors], which the hover card keeps
/// clear of.
enum ChartLine {
  /// Not at all: bars.
  none,

  /// Straight from one point to the next, broken across a gap of the axis.
  straight,

  /// Step-after: flat to the next point, then straight up or down.
  step,
}

/// One labelled position on the x axis.
@immutable
class ChartTick {
  const ChartTick({required this.at, required this.label});

  /// A share of the plot's width; see [ChartAxis.positions].
  final double at;
  final String label;
}

/// How painted ticks ([ChartAxisLabels.ticks]) sit in the axis band.
enum ChartTickLayout {
  /// Every tick, centred on its position, 6 px below the plot.
  belowPlot,

  /// Centred on its position at the bottom of the band, kept inside the
  /// plot's span; a tick that would crowd the one before it is left out.
  spaced,

  /// Every point labelled, 6 px below the plot: flat while the ticks fit
  /// side by side, turned on end when they don't, and thinned to every Nth
  /// one, first and last kept, only when even that collides. The band grows
  /// to the turned ticks' length.
  dense,
}

/// The category axis under the plot.
sealed class ChartAxisLabels {
  const ChartAxisLabels();

  /// One label per period, centred under its slot at the bottom of the band,
  /// cut with an ellipsis when it outgrows the slot.
  const factory ChartAxisLabels.slots(List<String> labels) = _SlotLabels;

  /// Labels at positions of their own, painted per [layout].
  const factory ChartAxisLabels.ticks(
    List<ChartTick> ticks, {
    ChartTickLayout layout,
  }) = _TickLabels;
}

final class _SlotLabels extends ChartAxisLabels {
  const _SlotLabels(this.labels);

  final List<String> labels;
}

final class _TickLabels extends ChartAxisLabels {
  const _TickLabels(this.ticks, {this.layout = ChartTickLayout.belowPlot});

  final List<ChartTick> ticks;
  final ChartTickLayout layout;
}

/// The one chart frame of `docs/design/00-design-system.md` §9, around a
/// series a chart paints itself: the value axis in a 56 px gutter, labels
/// 11 `textTertiary` ending 8 px before the plot; 1 px `line` gridlines on
/// clean ticks; the zero line in `lineStrong` when the values cross it; the
/// category axis in a 22 px band beneath. No vertical gridline, no border,
/// no animation: a chart whose marks travel (bars, §13) animates its own
/// values, reduced motion included, and hands the frame where they stand.
///
/// A chart supplies its values ([scaleValues] or [scale]), where its points
/// fall ([axis]), its axis labels, how it paints its series and its hover
/// cards; the frame owns the rest. Hovering picks a point per [hover] and
/// shows its card at once, clear of the marks ([marks]) and of the line
/// through the points ([anchors], joined per [line]).
///
/// No [LayoutBuilder]: panels lay some charts out by their intrinsic size,
/// which a layout builder cannot report. Everything is placed from the box's
/// size at layout, paint and hover time instead.
class ChartFrame extends StatefulWidget {
  const ChartFrame({
    super.key,
    required this.axis,
    required this.axisLabels,
    required this.paintSeries,
    required this.anchors,
    this.scaleValues = const [],
    this.scale,
    this.marks,
    this.line = ChartLine.none,
    this.hover = ChartHover.column,
    this.valueLabel,
    this.readouts,
    this.gridlines = 4,
    this.minStep = 1,
    this.plotInsets = defaultInsets,
    this.slotKeyPrefix = 'chartSlot',
    this.tooltipKey = const Key('chartTooltip'),
  });

  /// The plot's room above and below, inside the area right of the gutter
  /// and above the axis band: the largest dot's reach.
  static const defaultInsets = EdgeInsets.symmetric(
    vertical: AppChart.dotReach,
  );

  final ChartAxis axis;
  final ChartAxisLabels axisLabels;

  /// Every value the plot must hold.
  final List<num> scaleValues;

  /// The value range and gridlines, when the chart frames its series its
  /// own way (bars by sign); otherwise the padded [ChartScale.of] of
  /// [scaleValues].
  final ChartScale? scale;

  final ChartSeriesPainter paintSeries;

  /// The point of each period the hover card keeps clear of.
  final List<Offset> Function(ChartGeometry geometry) anchors;

  /// The bar of each period, for bar charts.
  final List<Rect> Function(ChartGeometry geometry)? marks;

  /// How the [anchors] are joined.
  final ChartLine line;

  final ChartHover hover;

  /// Formats a value for the left axis; without it the chart has no gutter.
  final String Function(num value)? valueLabel;

  /// The hover card per period, every chart's in the same styles; the
  /// caller signs and colours each figure per §2.3.
  final List<ChartReadout>? readouts;

  final int gridlines;

  /// The smallest gap between two gridlines; a chart of minor units
  /// passes 100.
  final num minStep;

  /// Room around the plot inside the area right of the gutter and above the
  /// axis band: a band above the plot for annotations, or a right inset so
  /// the last point's dot stays inside the chart.
  final EdgeInsets plotInsets;

  final String slotKeyPrefix;
  final Key tooltipKey;

  @override
  State<ChartFrame> createState() => _ChartFrameState();
}

class _ChartFrameState extends State<ChartFrame> {
  /// The point under the pointer: hover ephemera, not chart state.
  int? _hovered;

  void _hover(_FrameLayout layout, Offset local) {
    final size = context.size;
    if (size == null) return;
    final g = layout.geometry(size);
    final index = local.dy > size.height - layout.band(size)
        ? null
        : switch (widget.hover) {
            ChartHover.column when local.dx < g.plot.left => null,
            _ => g.nearest(local.dx),
          };
    if (index != _hovered) setState(() => _hovered = index);
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = ChartPaints.labelStyle(context);
    final painted = ChartPaints.painted(context, labelStyle);
    final valueLabel = widget.valueLabel;
    final scale =
        widget.scale ??
        ChartScale.of(
          widget.scaleValues,
          intervals: widget.gridlines,
          minStep: widget.minStep,
        );
    final layout = _FrameLayout(
      scale: scale,
      axis: widget.axis,
      labels: widget.axisLabels,
      gutter: valueLabel == null ? 0.0 : AppChart.valueGutter,
      insets: widget.plotInsets,
      tickStyle: painted,
      textDirection: Directionality.of(context),
    );
    final levels = valueLabel == null
        ? const <String>[]
        : scale.ticks.map(valueLabel).toList();
    final tooltips = widget.readouts?.map((r) => r.span(context)).toList();
    final count = widget.axis.count;
    final hovered = _hovered;
    // A line's guide comes and goes with its hover card.
    final guided =
        widget.line != ChartLine.none &&
        hovered != null &&
        hovered < count &&
        hovered < (tooltips?.length ?? 0);

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _FramePainter(
              colors: context.colors,
              layout: layout,
              levels: levels,
              labelStyle: painted,
              hovered: hovered,
              guide: guided ? hovered : null,
              paintSeries: widget.paintSeries,
            ),
          ),
        ),
        if (widget.axisLabels case _SlotLabels(:final labels))
          ClipRect(
            child: CustomMultiChildLayout(
              delegate: _SlotLabelsLayout(layout, labels.length),
              children: [
                for (var i = 0; i < labels.length; i++)
                  LayoutId(
                    id: i,
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: labelStyle,
                    ),
                  ),
              ],
            ),
          ),
        MouseRegion(
          onEnter: (event) => _hover(layout, event.localPosition),
          onHover: (event) => _hover(layout, event.localPosition),
          onExit: (_) => setState(() => _hovered = null),
          // One band per point over its column, for finding it and for a
          // screen reader: the card only exists while a pointer hovers.
          child: CustomMultiChildLayout(
            delegate: _ColumnsLayout(layout, widget.hover, count),
            children: [
              for (var i = 0; i < count; i++)
                LayoutId(
                  id: i,
                  child: Semantics(
                    key: Key('${widget.slotKeyPrefix}-$i'),
                    label: tooltips == null || i >= tooltips.length
                        ? null
                        : tooltips[i].toPlainText(),
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
        if ((hovered, tooltips) case (
          final hovered?,
          final tooltips?,
        ) when hovered < tooltips.length && hovered < count)
          LineChartTooltip(
            cardKey: widget.tooltipKey,
            message: tooltips[hovered],
            points: (size) => _tooltipPoints(layout.geometry(size)),
            marks: widget.marks == null
                ? null
                : (size) => widget.marks!(layout.geometry(size)),
            joinsNext: switch (widget.line) {
              ChartLine.none => (_) => false,
              ChartLine.straight => widget.axis.joins,
              ChartLine.step => null,
            },
            hovered: widget.line == ChartLine.step ? hovered * 2 : hovered,
            pointRadius: AppChart.dotReach,
            leftBound: layout.gutter,
            bottomInset: layout.band,
          ),
      ],
    );
  }

  /// The points the hover card keeps clear of. A step line's are its own
  /// corners, so the card avoids the treads and risers actually drawn: point
  /// i is corner 2i, the corner before it 2i − 1.
  List<Offset> _tooltipPoints(ChartGeometry g) {
    final anchors = widget.anchors(g);
    if (widget.line != ChartLine.step) return anchors;
    return [
      for (var i = 0; i < anchors.length; i++) ...[
        if (i > 0) Offset(anchors[i].dx, anchors[i - 1].dy),
        anchors[i],
      ],
    ];
  }
}

/// Where the frame's parts go in a box of a given size: the plot, the axis
/// band and the ticks in it. Shared by the painter, the labels, the hover
/// and the card, so none can drift off the others.
class _FrameLayout {
  _FrameLayout({
    required this.scale,
    required this.axis,
    required this.labels,
    required this.gutter,
    required this.insets,
    required this.tickStyle,
    required this.textDirection,
  });

  final ChartScale scale;
  final ChartAxis axis;
  final ChartAxisLabels labels;
  final double gutter;
  final EdgeInsets insets;
  final TextStyle tickStyle;
  final TextDirection textDirection;

  /// Below the plot, the gap to a tick's top.
  static const tickGap = AppSpacing.xsPlus;

  /// The clear space a [ChartTickLayout.spaced] axis keeps between ticks.
  static const spacedGap = AppSpacing.sm;

  /// The clear space a [ChartTickLayout.dense] axis keeps between ticks.
  static const denseGap = AppSpacing.xs;

  Size? _measured;
  _DenseTicks? _dense;

  /// The axis band's height. A box shorter than the band gives it all: a
  /// clipped axis is a worse chart, an overflow is a broken one.
  double band(Size size) =>
      math.min(_denseFor(size)?.height ?? AppChart.axisHeight, size.height);

  double _left() => gutter + insets.left;

  double _right(Size size) => math.max(_left(), size.width - insets.right);

  Rect plotRect(Size size) {
    final top = insets.top;
    final bottom = math.max(top, size.height - band(size) - insets.bottom);
    return Rect.fromLTRB(_left(), top, _right(size), bottom);
  }

  ChartGeometry geometry(Size size) =>
      ChartGeometry(plot: plotRect(size), scale: scale, axis: axis);

  /// The dense axis's fit for [size], measured once per size.
  _DenseTicks? _denseFor(Size size) {
    final labels = this.labels;
    if (labels is! _TickLabels || labels.layout != ChartTickLayout.dense) {
      return null;
    }
    if (_measured != size) {
      _measured = size;
      final left = _left();
      final right = _right(size);
      _dense = _DenseTicks.fit(
        labels: [for (final tick in labels.ticks) tick.label],
        style: tickStyle,
        textDirection: textDirection,
        xs: [for (final tick in labels.ticks) left + (right - left) * tick.at],
        width: size.width,
      );
    }
    return _dense;
  }

  /// Paints [ChartAxisLabels.ticks] in the band.
  void paintTicks(Canvas canvas, Size size, ChartGeometry g) {
    final labels = this.labels;
    if (labels is! _TickLabels) return;
    switch (labels.layout) {
      case ChartTickLayout.belowPlot:
        for (final tick in labels.ticks) {
          final painter = _painter(tick.label);
          painter.paint(
            canvas,
            Offset(g.xAt(tick.at) - painter.width / 2, g.plot.bottom + tickGap),
          );
          painter.dispose();
        }
      case ChartTickLayout.spaced:
        final top = size.height - band(size);
        var rightmost = double.negativeInfinity;
        for (final tick in labels.ticks) {
          final painter = _painter(tick.label);
          final left = (g.xAt(tick.at) - painter.width / 2)
              .clamp(
                g.plot.left,
                math.max(g.plot.left, size.width - painter.width),
              )
              .toDouble();
          if (left > rightmost + spacedGap) {
            painter.paint(
              canvas,
              Offset(left, top + (AppChart.axisHeight - painter.height)),
            );
            rightmost = left + painter.width;
          }
          painter.dispose();
        }
      case ChartTickLayout.dense:
        final dense = _denseFor(size);
        if (dense == null) return;
        final top = g.plot.bottom + tickGap;
        for (var i = 0; i < labels.ticks.length; i++) {
          if (!dense.shows(i)) continue;
          final tick = labels.ticks[i];
          final painter = _painter(tick.label);
          final left = dense.leftOf(i, g.xAt(tick.at), size.width);
          if (dense.rotated) {
            // Read bottom to top, the label's end against the plot it names.
            canvas
              ..save()
              ..translate(left, top + painter.width)
              ..rotate(-math.pi / 2);
            painter.paint(canvas, Offset.zero);
            canvas.restore();
          } else {
            painter.paint(
              canvas,
              Offset(left + (dense.widths[i] - painter.width) / 2, top),
            );
          }
          painter.dispose();
        }
    }
  }

  TextPainter _painter(String text) => TextPainter(
    text: TextSpan(text: text, style: tickStyle),
    textDirection: textDirection,
    maxLines: 1,
  )..layout();
}

/// How a [ChartTickLayout.dense] axis gives every point its tick.
///
/// Flat ticks while each fits beside its neighbours; turned on end, one line
/// height wide instead of a whole label, when they don't; and when even that
/// is too tight, every Nth one, keeping the first and the last. A point
/// without its tick can't be checked at a glance, so thinning is the last
/// resort rather than the rule.
@immutable
class _DenseTicks {
  const _DenseTicks({
    required this.widths,
    required this.lineHeight,
    required this.rotated,
    required this.height,
    this.shown,
  });

  factory _DenseTicks.fit({
    required List<String> labels,
    required TextStyle style,
    required TextDirection textDirection,
    required List<double> xs,
    required double width,
  }) {
    final sizes = <Size>[];
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: textDirection,
        maxLines: 1,
      )..layout();
      sizes.add(painter.size);
      painter.dispose();
    }
    // Rounded up: a fractional glyph run must not spill out of its box.
    final widths = [for (final size in sizes) size.width.ceilToDouble()];
    final lineHeight = sizes
        .fold(0.0, (high, size) => math.max(high, size.height))
        .ceilToDouble();
    final widest = widths.fold(0.0, math.max);

    final flat = _DenseTicks(
      widths: widths,
      lineHeight: lineHeight,
      rotated: false,
      height: math.max(AppChart.axisHeight, lineHeight),
    );
    if (flat._fits(xs, width)) return flat;

    final upright = _DenseTicks(
      widths: widths,
      lineHeight: lineHeight,
      rotated: true,
      height: widest,
    );
    if (upright._fits(xs, width)) return upright;

    // Even on end they collide: keep every Nth tick, with the smallest N that
    // clears, and always the first and the last so the span stays labelled.
    for (var step = 2; step < labels.length; step++) {
      final thinned = _DenseTicks(
        widths: widths,
        lineHeight: lineHeight,
        rotated: true,
        height: widest,
        shown: _everyNth(labels.length, step),
      );
      if (thinned._fits(xs, width)) return thinned;
    }
    return _DenseTicks(
      widths: widths,
      lineHeight: lineHeight,
      rotated: true,
      height: widest,
      shown: [0, if (labels.length > 1) labels.length - 1],
    );
  }

  /// `0, step, 2·step, …` and the last index, the regular tick nearest the
  /// end dropped when it would sit closer than [step] to the last one.
  static List<int> _everyNth(int count, int step) {
    final last = count - 1;
    return [
      for (var i = 0; i < last; i += step)
        if (i == 0 || last - i >= step) i,
      last,
    ];
  }

  /// Each tick's own width when it lies flat.
  final List<double> widths;

  /// The tallest tick's line height: a tick's width once it is turned.
  final double lineHeight;

  final bool rotated;

  /// The band the ticks take beneath the plot.
  final double height;

  /// The ticks shown, by index: all of them unless the axis was thinned.
  final List<int>? shown;

  bool shows(int index) => shown?.contains(index) ?? true;

  double _width(int index) => rotated ? lineHeight : widths[index];

  /// Where the tick [index], centred on [x], starts, clamped inside
  /// `[0, bound]`.
  double leftOf(int index, double x, double bound) {
    final width = _width(index);
    return (x - width / 2).clamp(0.0, math.max(0.0, bound - width));
  }

  bool _fits(List<double> xs, double bound) {
    final indices = shown ?? [for (var i = 0; i < xs.length; i++) i];
    for (var k = 1; k < indices.length; k++) {
      final previous = indices[k - 1];
      final current = indices[k];
      final previousEnd =
          leftOf(previous, xs[previous], bound) + _width(previous);
      if (leftOf(current, xs[current], bound) - previousEnd <
          _FrameLayout.denseGap) {
        return false;
      }
    }
    return true;
  }
}

/// Lays [ChartAxisLabels.slots] out one per slot, at the bottom of the band.
class _SlotLabelsLayout extends MultiChildLayoutDelegate {
  _SlotLabelsLayout(this.layout, this.count);

  final _FrameLayout layout;
  final int count;

  @override
  void performLayout(Size size) {
    final g = layout.geometry(size);
    final bandTop = size.height - layout.band(size);
    for (var i = 0; i < count; i++) {
      final label = layoutChild(
        i,
        BoxConstraints.tightFor(width: math.max(0.0, g.slot)),
      );
      positionChild(
        i,
        Offset(
          g.plot.left + g.slot * i,
          bandTop + AppChart.axisHeight - label.height,
        ),
      );
    }
  }

  @override
  bool shouldRelayout(_SlotLabelsLayout oldDelegate) => true;
}

/// Lays each point's band out over its column, above the axis band.
class _ColumnsLayout extends MultiChildLayoutDelegate {
  _ColumnsLayout(this.layout, this.hover, this.count);

  final _FrameLayout layout;
  final ChartHover hover;
  final int count;

  @override
  void performLayout(Size size) {
    final g = layout.geometry(size);
    final height = math.max(0.0, size.height - layout.band(size));
    for (var i = 0; i < count; i++) {
      final (left, right) = g.column(
        i,
        left: hover == ChartHover.nearest ? 0 : g.plot.left,
        right: size.width,
      );
      layoutChild(
        i,
        BoxConstraints.tightFor(width: right - left, height: height),
      );
      positionChild(i, Offset(left, 0));
    }
  }

  @override
  bool shouldRelayout(_ColumnsLayout oldDelegate) => true;
}

class _FramePainter extends CustomPainter {
  _FramePainter({
    required this.colors,
    required this.layout,
    required this.levels,
    required this.labelStyle,
    required this.hovered,
    required this.guide,
    required this.paintSeries,
  });

  final AppColors colors;
  final _FrameLayout layout;
  final List<String> levels;
  final TextStyle labelStyle;
  final int? hovered;

  /// The hovered point of a line, which takes a vertical guide.
  final int? guide;
  final ChartSeriesPainter paintSeries;

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = layout.geometry(size);
    final plot = geometry.plot;
    if (plot.width <= 0 || plot.height <= 0) return;
    final scale = geometry.scale;

    ChartPaints.grid(
      colors,
      canvas,
      size,
      plot,
      [for (final tick in scale.ticks) geometry.y(tick)],
      labels: levels,
      style: labelStyle,
    );
    if (scale.min < 0 && scale.max > 0) {
      final zero = geometry.y(0);
      ChartPaints.zeroLine(
        colors,
        canvas,
        Offset(plot.left, zero),
        Offset(size.width, zero),
      );
    }
    layout.paintTicks(canvas, size, geometry);
    if (guide case final index?) {
      final x = geometry.x(index);
      ChartPaints.hoverGuide(
        colors,
        canvas,
        Offset(x, plot.top),
        Offset(x, size.height - layout.band(size)),
      );
    }
    paintSeries(canvas, geometry, colors, hovered);
  }

  // The series painter is a closure, which can't be compared; a chart
  // repaints only when its widget rebuilds.
  @override
  bool shouldRepaint(_FramePainter oldDelegate) => true;
}
