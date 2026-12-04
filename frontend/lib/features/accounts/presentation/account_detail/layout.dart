import 'package:flutter/widgets.dart';

import '../../../../core/theme/tokens.dart';

/// The locale the account detail formats its dates in.
String detailLocale(BuildContext context) =>
    Localizations.localeOf(context).toString();

/// The chart's height, its 22 px category axis included.
const detailChartHeight = 220.0;

/// The fixed widths of the tables' right-hand columns.
const detailDateColumn = 96.0;
const detailAmountColumn = 136.0;
const detailChevronColumn = AppSizes.icon + AppSpacing.smPlus;
