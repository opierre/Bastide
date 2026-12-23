import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';

/// « ↗ 2,1 % vs avril »: an icon for the direction, an unsigned percent in
/// `positive` when the news is good and `negative` when it is bad, then what
/// it is compared with (`00` §2.3). Flat is `minus` in `textSecondary`. In a
/// table cell the column names the comparison, so there is no caption.
class TrendLine extends StatelessWidget {
  const TrendLine({
    super.key,
    required this.deltaPct,
    this.caption,
    this.riseIsBad = false,
  });

  /// The movement in percent: `2.1` for 2,1 %.
  final double deltaPct;
  final String? caption;

  /// For a figure where a rise is the bad outcome (expenses).
  final bool riseIsBad;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final (icon, color) = switch (deltaPct) {
      > 0 => (
        AppIcons.trendingUp,
        riseIsBad ? colors.negative : colors.positive,
      ),
      < 0 => (
        AppIcons.trendingDown,
        riseIsBad ? colors.positive : colors.negative,
      ),
      _ => (AppIcons.minus, colors.textSecondary),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: AppSizes.iconStatus, color: color),
        const SizedBox(width: AppSpacing.xs),
        Text(
          AppFormats.of(context).ratioPercent(deltaPct.abs() / 100, digits: 1),
          style: tabularNumberStyle(
            textTheme.bodySmall!,
          ).copyWith(color: color),
        ),
        if (caption case final caption?) ...[
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(color: colors.textTertiary),
            ),
          ),
        ],
      ],
    );
  }
}
