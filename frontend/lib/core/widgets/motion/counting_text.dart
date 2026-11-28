import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'measure_tween.dart';

/// A figure that counts from its old value to its new one through
/// [MeasureTween] (`00` §13): only the figure that heads a block counts;
/// amounts in rows change at once.
///
/// The value is an integer (money in minor units, a rate in basis points)
/// and stays one on every frame: [format] turns each step into the text for
/// the user's locale. Tabular numerals keep the digits from shifting while
/// they count, and while it counts the figure holds the width of the widest
/// value it travels between, so nothing beside it on its line moves. A
/// screen reader hears the final value only.
class CountingText extends StatefulWidget {
  const CountingText({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.colorOf,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final int value;

  /// Formats one step of the count, per locale.
  final String Function(int value) format;

  /// Merged over the ambient text style, then set in tabular numerals.
  final TextStyle? style;

  /// The colour of one step of the count, when it depends on the value (a
  /// signed amount turns from `negative` to `positive` as it crosses zero, so
  /// its colour always agrees with the sign it shows). `null` keeps [style]'s.
  final Color? Function(int value)? colorOf;

  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<CountingText> createState() => _CountingTextState();
}

class _CountingTextState extends State<CountingText> {
  /// The values the count travels between since it last came to rest, the
  /// one it started from first; empty at rest. Their widest sets the
  /// figure's width while it counts.
  final _span = <int>[];

  @override
  void didUpdateWidget(CountingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Under reduced motion the value lands at once: no count, no width to
    // hold.
    if (oldWidget.value == widget.value || MotionSpec.of(context).reduced) {
      return;
    }
    if (_span.isEmpty) _span.add(oldWidget.value);
    _span.add(widget.value);
  }

  void _settle() {
    if (!mounted || _span.isEmpty) return;
    setState(_span.clear);
  }

  /// The width of the widest value in [_span], set in [style].
  double _heldWidth(TextStyle style) {
    var widest = 0.0;
    for (final value in _span) {
      final painter = TextPainter(
        text: TextSpan(text: widget.format(value), style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest;
  }

  @override
  Widget build(BuildContext context) {
    final resolved = tabularNumberStyle(
      DefaultTextStyle.of(context).style.merge(widget.style),
    );
    final held = _span.isEmpty ? 0.0 : _heldWidth(resolved);
    return Semantics(
      label: widget.format(widget.value),
      excludeSemantics: true,
      child: MeasureTween<int>(
        value: widget.value,
        tween: IntTween.new,
        onEnd: _settle,
        builder: (context, shown, _) {
          final colorOf = widget.colorOf;
          final text = Text(
            widget.format(shown),
            style: colorOf == null
                ? resolved
                : resolved.copyWith(color: colorOf(shown) ?? resolved.color),
            textAlign: widget.textAlign,
            maxLines: widget.maxLines,
            overflow: widget.overflow,
          );
          return held == 0
              ? text
              : ConstrainedBox(
                  constraints: BoxConstraints(minWidth: held),
                  child: text,
                );
        },
      ),
    );
  }
}
