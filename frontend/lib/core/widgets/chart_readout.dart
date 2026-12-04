import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// What a chart's hover card reads for one point (`00` §9 « Hover »): the
/// period, then its figures, then an optional note. One set of styles for
/// every chart, so no card reads differently from the next:
///
/// - [title], the period: 11 `textSecondary`;
/// - [value], one figure per line: 12 `text`, or [valueColor] when the
///   figure is signed and coloured per §2.3;
/// - [note], a remark on the point: 11 `textSecondary`, or [noteColor].
///
/// Figures are tabular throughout. The caller formats every string; the
/// readout only lays them out.
@immutable
class ChartReadout {
  const ChartReadout({
    required this.title,
    required this.value,
    this.valueColor,
    this.note,
    this.noteColor,
  });

  final String title;

  /// The point's figures, one per line when there are several.
  final String value;
  final Color? valueColor;
  final String? note;
  final Color? noteColor;

  /// The card's text, styled from [context]'s theme.
  InlineSpan span(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final small = tabularNumberStyle(textTheme.labelSmall!);
    final note = this.note;
    return TextSpan(
      children: [
        TextSpan(
          text: '$title\n',
          style: small.copyWith(color: colors.textSecondary),
        ),
        TextSpan(
          text: value,
          style: tabularNumberStyle(
            textTheme.bodySmall!,
          ).copyWith(color: valueColor ?? colors.text),
        ),
        if (note != null)
          TextSpan(
            text: '\n$note',
            style: small.copyWith(color: noteColor ?? colors.textSecondary),
          ),
      ],
    );
  }
}
