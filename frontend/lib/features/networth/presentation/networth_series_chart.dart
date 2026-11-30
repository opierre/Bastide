import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/app_link.dart';
import '../../../core/widgets/app_segmented.dart';
import '../../../core/widgets/chart_frame.dart';
import '../../../core/widgets/chart_scale.dart';
import '../../../core/widgets/chart_style.dart';
import '../../../l10n/app_localizations.dart';
import '../application/networth_controller.dart';
import '../domain/networth_summary.dart';
import 'declared_balances_modal.dart';

/// « Patrimoine net » (`15-synthese.md` §3b): the closed-month series as a
/// line / area over the range picked on its heading line.
///
/// The chart must not look like it knows something it doesn't: a month the
/// API omitted is simply not drawn, and a month whose accounts total the user
/// declared is drawn dashed, never passed off as an imported figure. What is
/// held flat is said in « À savoir », not here.
class NetworthSeriesSection extends ConsumerWidget {
  const NetworthSeriesSection({super.key, required this.summary});

  final NetWorthSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final range = ref.watch(networthRangeProvider);
    final series = pointsInRange(summary.series, range);
    final hasDeclared = series.any((point) => point.declared);
    final monthFormat = DateFormat.yMMMM(locale);

    return Column(
      key: const Key('networthSeriesSection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The heading line (`00` §7): the title, the range it shows, and the
        // segmented control on the right.
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              Text(l10n.networthSeriesTitle, style: textTheme.titleSmall),
              if (series.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    l10n.networthSeriesRange(
                      monthFormat.format(series.first.month),
                      monthFormat.format(series.last.month),
                    ),
                    key: const Key('networthSeriesRange'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              AppSegmented<NetworthRange>(
                key: const Key('networthRangeSwitch'),
                value: range,
                onChanged: ref.read(networthRangeProvider.notifier).set,
                // Widest first, so the segments read largest to smallest.
                segments: [
                  AppSegment(
                    key: const Key('networthRangeAll'),
                    value: NetworthRange.all,
                    label: l10n.networthRangeAll,
                  ),
                  AppSegment(
                    key: const Key('networthRangeThreeYears'),
                    value: NetworthRange.threeYears,
                    label: l10n.networthRangeThreeYears,
                  ),
                  AppSegment(
                    key: const Key('networthRangeYear'),
                    value: NetworthRange.year,
                    label: l10n.networthRangeYear,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: AppNetworth.chartHeight,
          child: series.isEmpty
              ? Center(
                  child: Text(
                    l10n.networthSeriesEmpty,
                    key: const Key('networthSeriesEmpty'),
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                )
              : NetworthSeriesPlot(
                  key: const Key('networthSeriesPlot'),
                  months: [for (final point in series) point.month],
                  values: [for (final point in series) point.netWorthMinor],
                  declared: [for (final point in series) point.declared],
                  currency: summary.currency,
                ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            if (hasDeclared) ...[
              _LegendEntry(
                key: const Key('networthLegendLedger'),
                label: l10n.networthLegendLedger,
                dashed: false,
              ),
              const SizedBox(width: AppSpacing.md),
              _LegendEntry(
                key: const Key('networthLegendDeclared'),
                label: l10n.networthLegendDeclared,
                dashed: true,
              ),
            ],
            const Spacer(),
            AppLink(
              key: const Key('networthDeclaredOpen'),
              label: l10n.networthDeclaredOpen,
              onTap: () =>
                  showDeclaredBalances(context, currency: summary.currency),
            ),
          ],
        ),
      ],
    );
  }
}

/// One legend item: a short `accent` stroke, solid or dashed, and its label
/// in 12 `textSecondary`.
class _LegendEntry extends StatelessWidget {
  const _LegendEntry({super.key, required this.label, required this.dashed});

  final String label;
  final bool dashed;

  /// The swatch: as long as a dash and a gap twice over, as thick as the line.
  static const _swatch = Size(
    (AppChart.dash + AppChart.dashGap) * 2,
    AppChart.lineStroke,
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: _swatch,
          painter: _StrokeSwatchPainter(
            dashed: dashed,
            color: context.colors.accent,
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

class _StrokeSwatchPainter extends CustomPainter {
  _StrokeSwatchPainter({required this.dashed, required this.color});

  final bool dashed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height / 2)
      ..lineTo(size.width, size.height / 2);
    canvas.drawPath(
      dashed ? ChartPaints.dashed(path) : path,
      _seriesStroke(color),
    );
  }

  @override
  bool shouldRepaint(_StrokeSwatchPainter oldDelegate) =>
      oldDelegate.dashed != dashed || oldDelegate.color != color;
}

/// The series line's stroke, shared by the chart and its legend: the shared
/// curve stroke, butt-capped so a dash ends where the rhythm says.
Paint _seriesStroke(Color color) =>
    ChartPaints.stroke(color)..strokeCap = StrokeCap.butt;

/// The line / area itself (`00` §9, [AppChart]), through the shared
/// [ChartFrame]: a 2 px `accent` line over an `accent` 10 % area, a small dot
/// on each month (up to [AppChart.dotCeiling]) and a full-size one on the
/// last, y gridlines on clean ticks around the series (see [ChartScale]), and
/// month labels under the points.
///
/// Points sit on the calendar ([ChartAxis.months]), not on their index: a
/// month the API omitted leaves its slot empty, and the line breaks there
/// rather than bridging it, since a segment across the gap would draw a value
/// nobody measured. A segment touching a declared month is dashed. Over a
/// year, every point keeps its label; past that, labels go to evenly spaced
/// months so they never collide.
///
/// Hovering picks the nearest month, enlarges its point to the last month's
/// dot and names its net worth in the card every chart uses.
class NetworthSeriesPlot extends StatelessWidget {
  const NetworthSeriesPlot({
    super.key,
    required this.months,
    required this.values,
    required this.currency,
    this.declared = const [],
  });

  /// First day of each month drawn, oldest first: exactly the API's months.
  final List<DateTime> months;

  /// Net worth per month, same length as [months].
  final List<int> values;

  /// Whether each month's accounts total was declared rather than imported;
  /// same length as [months], or empty when none is.
  final List<bool> declared;
  final String currency;

  /// Past this many months, labels go to evenly spaced months.
  static const _maxLabels = 12;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final axis = ChartAxis.months(months);
    final span = months.isEmpty
        ? 0
        : _index(months.last) - _index(months.first);
    final monthLabel = DateFormat.MMM(locale).format;
    // Past a year the month alone is ambiguous: « janv. 24 ».
    final longMonthLabel = DateFormat('MMM yy', locale).format;
    final stride = (span / (_maxLabels - 1)).ceil();
    final evenMonths = [
      if (span >= _maxLabels)
        for (var offset = 0; offset <= span; offset += stride)
          DateTime(months.first.year, months.first.month + offset),
    ];

    return ChartFrame(
      axis: axis,
      // Up to a year: a month label under each point drawn, none under an
      // omitted month. Longer: a label every `stride` calendar months from
      // the first, data or not, so the axis keeps an even rhythm.
      axisLabels: ChartAxisLabels.ticks([
        if (span < _maxLabels)
          for (var i = 0; i < months.length; i++)
            ChartTick(at: axis.positions[i], label: monthLabel(months[i]))
        else
          for (final month in evenMonths)
            ChartTick(at: axis.at(month), label: longMonthLabel(month)),
      ]),
      // Past the highest and lowest months to clean ticks, so neither the
      // peak nor the trough lies on the plot's edge. Minor units, so no tick
      // on cents.
      scale: ChartScale.of(values, intervals: 2, minStep: 100),
      valueLabel: (minor) => NumberFormat.compactSimpleCurrency(
        locale: locale,
        name: currency,
      ).format(minor.round() / 100).replaceAll('-', '−'),
      plotInsets: const EdgeInsets.only(
        top: AppChart.dotReach,
        right: AppChart.dotReach,
      ),
      hover: ChartHover.nearest,
      line: ChartLine.straight,
      tooltips: [
        for (var i = 0; i < months.length; i++)
          _tooltip(i, l10n, locale, textTheme),
      ],
      slotKeyPrefix: 'networthSeriesSlot',
      tooltipKey: const Key('networthSeriesTooltip'),
      anchors: _points,
      paintSeries: (canvas, g, colors, hovered) {
        if (values.isEmpty) return;
        final plot = g.plot;
        final points = _points(g);

        // Contiguous runs of months: the line and its area break at every
        // gap.
        final runs = <List<Offset>>[];
        for (var i = 0; i < points.length; i++) {
          if (i > 0 && axis.joins(i - 1)) {
            runs.last.add(points[i]);
          } else {
            runs.add([points[i]]);
          }
        }

        final area = ChartPaints.area(colors.accent);
        for (final run in runs.where((run) => run.length > 1)) {
          final path = Path()..addPolygon(run, false);
          canvas.drawPath(
            Path.from(path)
              ..lineTo(run.last.dx, plot.bottom)
              ..lineTo(run.first.dx, plot.bottom)
              ..close(),
            area,
          );
        }
        // Segment by segment, so the dashing follows each month's source.
        final solid = Path();
        final dashed = Path();
        for (var i = 1; i < points.length; i++) {
          if (!axis.joins(i - 1)) continue;
          final segment = Path()
            ..moveTo(points[i - 1].dx, points[i - 1].dy)
            ..lineTo(points[i].dx, points[i].dy);
          if (_isDeclared(i - 1) || _isDeclared(i)) {
            dashed.addPath(ChartPaints.dashed(segment), Offset.zero);
          } else {
            solid.addPath(segment, Offset.zero);
          }
        }
        canvas.drawPath(solid, ChartPaints.stroke(colors.accent));
        canvas.drawPath(dashed, _seriesStroke(colors.accent));

        // A small dot on every month while they stay few (a lone month
        // between two gaps has no segment, so its dot is all that draws it),
        // and the last month's and the hovered one's at full size.
        final last = points.length - 1;
        for (var i = 0; i < points.length; i++) {
          final large = i == last || i == hovered;
          if (!large && points.length > AppChart.dotCeiling) continue;
          ChartPaints.dot(
            colors,
            canvas,
            points[i],
            large ? AppChart.currentDotRadius : AppChart.pointDotRadius,
            colors.accent,
          );
        }
      },
    );
  }

  static int _index(DateTime month) => month.year * 12 + month.month - 1;

  bool _isDeclared(int i) => i < declared.length && declared[i];

  /// Each month's point.
  List<Offset> _points(ChartGeometry g) => [
    for (var i = 0; i < values.length; i++) Offset(g.x(i), g.y(values[i])),
  ];

  /// The month and its net worth (neutral, like every net-worth figure) and,
  /// for a declared month, that it was declared: the dash alone is easy to
  /// miss on a single point.
  TextSpan _tooltip(
    int i,
    AppLocalizations l10n,
    String locale,
    TextTheme textTheme,
  ) {
    final month = DateFormat.yMMMM(locale).format(months[i]);
    return TextSpan(
      children: [
        TextSpan(
          text: '${_capitalize(month)}\n',
          style: tabularNumberStyle(textTheme.labelSmall!),
        ),
        TextSpan(
          text: formatAmount(
            amountMinor: values[i],
            currency: currency,
            locale: locale,
          ),
          style: tabularNumberStyle(textTheme.bodySmall!),
        ),
        if (_isDeclared(i))
          TextSpan(
            text: '\n${l10n.networthLegendDeclared}',
            style: textTheme.labelSmall,
          ),
      ],
    );
  }
}

String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
