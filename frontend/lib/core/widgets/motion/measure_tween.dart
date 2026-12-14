import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// A value that travels from its old value to its new one on the `measure`
/// clock (`00` §13): the one building block for figures, meters and bars.
///
/// The first build draws [value] where it is, without animating, unless
/// [from] is given: then it grows from [from] on the slower `grow` clock (the
/// dashboard's bars, `00` §13 « First paint »). A later change travels from what is drawn now, so a change that interrupts
/// another lands on the newest value. Under reduced motion every change
/// lands at once.
class MeasureTween<T> extends StatefulWidget {
  const MeasureTween({
    super.key,
    required this.value,
    required this.builder,
    this.tween,
    this.from,
    this.child,
    this.onEnd,
  });

  /// Where the value is going.
  final T value;

  /// Draws the value as it is on this frame.
  final ValueWidgetBuilder<T> builder;

  /// Makes an empty tween of the right kind ([IntTween.new],
  /// [ColorTween.new], ...). The default [Tween] only interpolates types with
  /// `+`, `-` and `*` that stay in their type, such as [double] or [Offset];
  /// an [int] needs [IntTween].
  final Tween<T> Function()? tween;

  /// Where the first paint grows from; null draws [value] where it is.
  final T? from;

  /// Passed to [builder] unchanged: a subtree that does not depend on the
  /// value.
  final Widget? child;

  /// Called when a change has finished travelling.
  final VoidCallback? onEnd;

  @override
  State<MeasureTween<T>> createState() => _MeasureTweenState<T>();
}

class _MeasureTweenState<T> extends State<MeasureTween<T>> {
  /// The first paint is growing from [MeasureTween.from]. No setState when
  /// it ends: the clock only matters when the next change starts, which
  /// rebuilds anyway.
  late bool _growing = widget.from != null;

  @override
  Widget build(BuildContext context) {
    final spec = MotionSpec.of(context);
    return TweenAnimationBuilder<T>(
      // A fresh tween each build: on first build it starts at [from], or
      // where it ends when there is none, so the value is drawn, not grown;
      // later builds only read `end`, so values travel from the one on screen.
      tween: (widget.tween?.call() ?? Tween<T>())
        ..begin = widget.from
        ..end = widget.value,
      duration: spec.duration(_growing ? MotionKind.grow : MotionKind.measure),
      curve: _growing ? spec.growCurve : spec.curve,
      onEnd: () {
        _growing = false;
        widget.onEnd?.call();
      },
      builder: widget.builder,
      child: widget.child,
    );
  }
}
