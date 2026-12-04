import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'category_label.dart';
import 'chart_series.dart';
import 'chart_style.dart';

/// How a legend entry draws its series.
enum ChartLegendMark {
  /// A category label's dot ([CategoryLabel.dotSize], radius 2): a series
  /// told apart by its colour.
  dot,

  /// A short solid stroke, as thick as the line.
  stroke,

  /// The same stroke, dashed: a stretch drawn dashed on the chart.
  dashed,
}

/// One legend entry of a chart (`00` §9 « Legend »): its [mark] in the
/// series [color], then its [label] in 12 `textSecondary`.
class ChartLegendEntry extends StatelessWidget {
  const ChartLegendEntry({
    super.key,
    required this.label,
    required this.color,
    this.mark = ChartLegendMark.dot,
  });

  final String label;
  final Color color;
  final ChartLegendMark mark;

  /// A stroke's swatch: as long as a dash and a gap twice over, as thick as
  /// the line.
  static const _swatch = Size(
    (AppChart.dash + AppChart.dashGap) * 2,
    AppChart.lineStroke,
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        switch (mark) {
          ChartLegendMark.dot => Container(
            width: CategoryLabel.dotSize,
            height: CategoryLabel.dotSize,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadii.bar),
            ),
          ),
          ChartLegendMark.stroke || ChartLegendMark.dashed => CustomPaint(
            size: _swatch,
            painter: _StrokeSwatchPainter(
              dashed: mark == ChartLegendMark.dashed,
              color: color,
            ),
          ),
        },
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
      ChartSeries.dashedStroke(color),
    );
  }

  @override
  bool shouldRepaint(_StrokeSwatchPainter oldDelegate) =>
      oldDelegate.dashed != dashed || oldDelegate.color != color;
}
