import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'chart_frame.dart';
import 'chart_scale.dart';
import 'chart_style.dart';
import 'motion/measure_tween.dart';

/// Bars by sign (`docs/design/00-design-system.md` §9): one bar per period,
/// at most 18 px wide, radius 3 on the outer end; `positive` above zero,
/// `negative` below. A period in [provisional] (the month in progress) is
/// hatched rather than filled. The value axis fits the bars' own range
/// ([ChartScale.signedBars]), so they fill the plot.
///
/// The first paint draws the bars where they are. When [values] change
/// later (the period changes), each bar travels from its height to its new
/// one on the `measure` clock (`00` §13), through [MeasureTween]; the axis,
/// the labels and the hover read the new values at once. Under reduced
/// motion the bars land at once.
class SignedBarChart extends StatelessWidget {
  const SignedBarChart({
    super.key,
    required this.values,
    required this.labels,
    this.provisional = const {},
    this.valueLabel,
    this.tooltips,
    this.minStep = 1,
  });

  /// One value per period, oldest first.
  final List<num> values;
  final List<String> labels;
  final Set<int> provisional;
  final String Function(num value)? valueLabel;
  final List<InlineSpan>? tooltips;
  final num minStep;

  /// About how many gaps the gridlines leave, as on every chart frame.
  static const gridlines = 4;

  /// The bar of period [index], from zero to its value.
  static Rect barRect(ChartGeometry g, int index, num value) {
    final width = math.min(AppChart.barMaxWidth, g.slot * 0.6);
    final zero = g.y(0);
    final top = g.y(value);
    return Rect.fromLTRB(
      g.x(index) - width / 2,
      math.min(zero, top),
      g.x(index) + width / 2,
      math.max(zero, top),
    );
  }

  @override
  Widget build(BuildContext context) {
    List<Rect> bars(ChartGeometry g) => [
      for (var i = 0; i < values.length; i++) barRect(g, i, values[i]),
    ];
    final scale = ChartScale.signedBars(
      values,
      intervals: gridlines,
      minStep: minStep,
    );

    return MeasureTween<BarHeights>(
      value: BarHeights.of(values),
      tween: BarHeightsTween.new,
      builder: (context, shown, _) => ChartFrame(
        scaleValues: values,
        scale: scale,
        axis: ChartAxis.periods(labels.length),
        axisLabels: ChartAxisLabels.slots(labels),
        valueLabel: valueLabel,
        tooltips: tooltips,
        minStep: minStep,
        gridlines: gridlines,
        slotKeyPrefix: 'signedBarSlot',
        tooltipKey: const Key('signedBarTooltip'),
        marks: bars,
        anchors: (g) => [
          for (var i = 0; i < values.length; i++)
            Offset(g.x(i), g.y(values[i])),
        ],
        paintSeries: (canvas, g, colors, hovered) {
          for (var i = 0; i < values.length; i++) {
            // A bar still travelling from a height the new axis no longer
            // holds stays inside the plot.
            final value = shown
                .at(i, values[i])
                .clamp(g.scale.min, g.scale.max);
            if (value == 0) continue;
            final rect = barRect(g, i, value);
            const r = Radius.circular(AppChart.barRadius);
            final shape = value > 0
                ? RRect.fromRectAndCorners(rect, topLeft: r, topRight: r)
                : RRect.fromRectAndCorners(rect, bottomLeft: r, bottomRight: r);
            final color = value > 0 ? colors.positive : colors.negative;
            if (provisional.contains(i)) {
              ChartPaints.hatch(canvas, Path()..addRRect(shape), color);
            } else {
              canvas.drawRRect(shape, Paint()..color = color);
            }
          }
        },
      ),
    );
  }
}

/// Stacked bars (`00` §9), capital and interest: [base] in `accent` at the
/// bottom, [top] in `textTertiary` above, 2 px apart, radius 2 on top. Both
/// are non-negative. A period in [provisional] is hatched.
///
/// Like [SignedBarChart], the first paint draws the bars where they are and
/// a later change of [base] or [top] makes both segments travel on the
/// `measure` clock; under reduced motion they land at once.
class StackedBarChart extends StatelessWidget {
  const StackedBarChart({
    super.key,
    required this.base,
    required this.top,
    required this.labels,
    this.provisional = const {},
    this.valueLabel,
    this.tooltips,
    this.minStep = 1,
  });

  final List<num> base;
  final List<num> top;
  final List<String> labels;
  final Set<int> provisional;
  final String Function(num value)? valueLabel;
  final List<InlineSpan>? tooltips;
  final num minStep;

  /// The two segments of period [index]: base, then top (empty when 0).
  static (Rect, Rect) segments(ChartGeometry g, int index, num base, num top) {
    final width = math.min(AppChart.barMaxWidth, g.slot * 0.6);
    final left = g.x(index) - width / 2;
    final zero = g.y(0);
    final baseTop = g.y(base);
    final lower = Rect.fromLTRB(left, baseTop, left + width, zero);
    if (top <= 0) return (lower, Rect.zero);
    final upperBottom = baseTop - (base > 0 ? AppChart.stackGap : 0);
    final upperTop = math.min(upperBottom, g.y(base + top));
    return (lower, Rect.fromLTRB(left, upperTop, left + width, upperBottom));
  }

  @override
  Widget build(BuildContext context) {
    assert(base.length == top.length, 'one top per base');
    final totals = [for (var i = 0; i < base.length; i++) base[i] + top[i]];

    return MeasureTween<BarHeights>(
      // Bases then tops, one list, so both segments share the one clock.
      value: BarHeights.of([...base, ...top]),
      tween: BarHeightsTween.new,
      builder: (context, shown, _) => ChartFrame(
        scaleValues: [...totals, 0],
        axis: ChartAxis.periods(labels.length),
        axisLabels: ChartAxisLabels.slots(labels),
        valueLabel: valueLabel,
        tooltips: tooltips,
        minStep: minStep,
        slotKeyPrefix: 'stackedBarSlot',
        tooltipKey: const Key('stackedBarTooltip'),
        marks: (g) => [
          for (var i = 0; i < base.length; i++)
            Rect.fromLTRB(
              segments(g, i, base[i], top[i]).$1.left,
              g.y(totals[i]),
              segments(g, i, base[i], top[i]).$1.right,
              g.y(0),
            ),
        ],
        anchors: (g) => [
          for (var i = 0; i < base.length; i++) Offset(g.x(i), g.y(totals[i])),
        ],
        paintSeries: (canvas, g, colors, hovered) {
          const r = Radius.circular(AppChart.stackRadius);
          final n = base.length;
          for (var i = 0; i < n; i++) {
            final shownBase = shown.at(i, base[i]).clamp(0, g.scale.max);
            final shownTop = shown
                .at(n + i, top[i])
                .clamp(0, g.scale.max - shownBase);
            final (lower, upper) = segments(g, i, shownBase, shownTop);
            final hasTop = !upper.isEmpty;
            void draw(Rect rect, Color color, {required bool rounded}) {
              if (rect.isEmpty) return;
              final shape = rounded
                  ? RRect.fromRectAndCorners(rect, topLeft: r, topRight: r)
                  : RRect.fromRectAndCorners(rect);
              if (provisional.contains(i)) {
                ChartPaints.hatch(canvas, Path()..addRRect(shape), color);
              } else {
                canvas.drawRRect(shape, Paint()..color = color);
              }
            }

            draw(lower, colors.accent, rounded: !hasTop);
            draw(upper, colors.textTertiary, rounded: true);
          }
        },
      ),
    );
  }
}

/// The heights a bar chart draws, one per bar, as a value [MeasureTween] can
/// carry: equal when the numbers are, so rebuilding a chart with the same
/// data starts no travel.
@immutable
class BarHeights {
  const BarHeights(this.values);

  BarHeights.of(List<num> values)
    : values = List.unmodifiable([for (final v in values) v.toDouble()]);

  final List<double> values;

  /// The height of bar [index], or [fallback] for a bar these heights do
  /// not have (a bar new to the chart, drawn at its own height).
  double at(int index, num fallback) =>
      index < values.length ? values[index] : fallback.toDouble();

  @override
  bool operator ==(Object other) =>
      other is BarHeights && listEquals(other.values, values);

  @override
  int get hashCode => Object.hashAll(values);
}

/// Travels each bar from its old height to its new one. A bar with no old
/// height (the chart gained a period) is new, so it just appears at its
/// height (`00` §13).
class BarHeightsTween extends Tween<BarHeights> {
  BarHeightsTween({super.begin, super.end});

  @override
  BarHeights lerp(double t) {
    final from = begin?.values ?? const <double>[];
    final to = end?.values ?? const <double>[];
    return BarHeights([
      for (var i = 0; i < to.length; i++)
        i < from.length ? from[i] + (to[i] - from[i]) * t : to[i],
    ]);
  }
}
