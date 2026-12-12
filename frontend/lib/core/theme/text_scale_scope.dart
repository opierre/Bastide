import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'tokens.dart';

/// Scales [child]'s text by [factor] on top of the system's own text scale,
/// through [MediaQuery], so every [Text], field and chart label that reads
/// the ambient [TextScaler] grows together.
class AppTextScaleScope extends StatelessWidget {
  const AppTextScaleScope({
    super.key,
    required this.factor,
    required this.child,
  });

  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Only tests and the reference scale ask for × 1.0; users pick « Grand » or more.
    if (factor == AppTextScale.normal) return child;
    final media = MediaQuery.of(context);
    final scaler = _ScaledTextScaler(media.textScaler, factor);
    final theme = Theme.of(context);
    final fieldText = theme.textTheme.bodyMedium!;
    final growth =
        _lineHeight(fieldText, scaler) -
        _lineHeight(fieldText, media.textScaler);
    return MediaQuery(
      data: media.copyWith(textScaler: scaler),
      // Fields keep their height while their text grows (`00` §3).
      child: Theme(
        data: theme.copyWith(
          inputDecorationTheme: theme.inputDecorationTheme.copyWith(
            contentPadding: AppTheme.fieldPadding(textGrowth: growth),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// A line of [style]'s height once [scaler] applies: it moves in whole
/// pixels with some fonts, so it is measured rather than multiplied.
double _lineHeight(TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  );
  final height = painter.preferredLineHeight;
  painter.dispose();
  return height;
}

/// [base], then multiplied by [factor]: the user's choice composes with the
/// system's accessibility scale instead of replacing it.
@immutable
class _ScaledTextScaler extends TextScaler {
  const _ScaledTextScaler(this.base, this.factor);

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is _ScaledTextScaler &&
      other.base == base &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}
