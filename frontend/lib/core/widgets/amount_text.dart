import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Locale-formatted, tabular-figure money text with the sign color rule
/// (income positive = green, expense negative = red).
/// Takes the canonical integer-minor-units + currency code and formats only
/// at the presentation edge, through [AppFormats] — see the flutter-frontend
/// skill.
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.amountMinor,
    required this.currency,
    this.style,
    this.showPositiveSign = false,
    this.colorize = true,
    this.maxLines,
  });

  final int amountMinor;
  final String currency;
  final TextStyle? style;

  /// Prefix positive amounts with `+`. Off for balances (a balance isn't a
  /// movement); on for transaction amounts, where the explicit sign is what
  /// keeps the income/expense distinction from resting on color alone.
  final bool showPositiveSign;

  /// Apply the semantic money colors. Turn off where the amount is a neutral
  /// figure — a total, a form value — rather than an inflow or outflow.
  final bool colorize;

  /// Caps the amount at this many lines, ellipsizing past it. Set to 1 in a
  /// column narrow enough to wrap: an amount broken across two lines stops
  /// reading as one figure, and « 2 850,00 » over « € » is worse than a clipped
  /// number the user can widen the window to see.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final formatted = AppFormats.of(
      context,
    ).money(amountMinor, currency: currency, signed: showPositiveSign);
    final base = style ?? DefaultTextStyle.of(context).style;
    final color = colorize
        ? amountSignColor(context, amountMinor) ?? base.color
        : base.color;

    return Text(
      formatted,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: tabularNumberStyle(base).copyWith(color: color),
    );
  }
}

/// The sign colour of an amount (`00` §2.3): `positive` for an inflow,
/// `negative` for an outflow, `null` for zero, which keeps the text's own
/// colour.
Color? amountSignColor(BuildContext context, int amountMinor) =>
    switch (amountMinor) {
      > 0 => context.colors.positive,
      < 0 => context.colors.negative,
      _ => null,
    };
