import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// A row added at the top of a list, a finished import (`00` §13 Lists).
///
/// While [arriving] is true when the row is first built (or turns true
/// later), the row opens its place over `move`, pushing the rows below,
/// with its [highlight] already at full strength. The highlight holds, then
/// fades over its last second ([MotionSpec.highlightFade]), [hold] after the
/// row arrived. Under reduced motion the row takes its place at once and
/// fades in over `enter`, tint and text together; the highlight's own fade
/// stays.
///
/// One clock, [hold] long, drives all three phases, so the list and its
/// controller own no timer and no animation. A row that never arrives is
/// drawn as it is.
class RowArrival extends StatefulWidget {
  const RowArrival({
    super.key,
    required this.arriving,
    required this.highlight,
    required this.hold,
    required this.child,
  });

  /// Whether the row has just been added. Read when the row is first built
  /// and whenever it turns true again; turning false does not stop a run.
  final bool arriving;

  /// The ground painted under the row while it is highlighted.
  final Color highlight;

  /// How long the highlight lasts from the row's arrival, its fade included.
  final Duration hold;

  final Widget child;

  @override
  State<RowArrival> createState() => _RowArrivalState();
}

class _RowArrivalState extends State<RowArrival>
    with SingleTickerProviderStateMixin {
  // At rest at 1: a row drawn where it is, without highlight.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    value: 1,
    // Flutter shortens a normal controller to almost nothing when the
    // platform disables animations; the hold and the highlight's fade stay
    // under reduced motion (`00` §13), so this one keeps its duration.
    animationBehavior: AnimationBehavior.preserve,
  );

  /// Whether the row ever arrived; until then it is drawn as it is, with no
  /// wrapper around it.
  bool _arrived = false;

  @override
  void initState() {
    super.initState();
    _clock.duration = widget.hold;
    if (widget.arriving) _arrive();
  }

  @override
  void didUpdateWidget(RowArrival oldWidget) {
    super.didUpdateWidget(oldWidget);
    _clock.duration = widget.hold;
    if (widget.arriving && !oldWidget.arriving) _arrive();
  }

  void _arrive() {
    _arrived = true;
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_arrived) return widget.child;
    final spec = MotionSpec.of(context);
    return AnimatedBuilder(
      animation: _clock,
      builder: (context, child) {
        final elapsed = widget.hold * _clock.value;
        final phases = RowArrivalPhases.at(
          elapsed,
          hold: widget.hold,
          spec: spec,
        );
        return ClipRect(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            heightFactor: phases.open,
            child: Opacity(
              opacity: phases.opacity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.highlight.withValues(
                    alpha: widget.highlight.a * phases.tint,
                  ),
                ),
                child: child,
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Where a [RowArrival] stands [elapsed] after the row arrived, each phase
/// from 0 to 1 on the shared curve.
@immutable
class RowArrivalPhases {
  const RowArrivalPhases({
    required this.open,
    required this.opacity,
    required this.tint,
  });

  factory RowArrivalPhases.at(
    Duration elapsed, {
    required Duration hold,
    required MotionSpec spec,
  }) {
    final curve = spec.curve;
    double progress(Duration from, Duration length) {
      if (length <= Duration.zero) return elapsed >= from ? 1 : 0;
      final t = (elapsed - from).inMicroseconds / length.inMicroseconds;
      return curve.transform(t.clamp(0.0, 1.0));
    }

    final move = spec.duration(MotionKind.move);
    // With no travel (reduced motion) the row is announced by a fade.
    final opens = move > Duration.zero;
    final fade = spec.highlightFade < hold ? spec.highlightFade : hold;
    return RowArrivalPhases(
      open: opens ? progress(Duration.zero, move) : 1,
      opacity: opens
          ? 1
          : progress(Duration.zero, spec.duration(MotionKind.appear)),
      tint: 1 - progress(hold - fade, fade),
    );
  }

  /// How much of its height the row takes.
  final double open;

  /// The row's opacity, tint and text together.
  final double opacity;

  /// The strength of the highlight.
  final double tint;
}
