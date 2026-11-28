import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';
import 'appear_transition.dart';

/// A route for a surface that appears over the panel (`00` §13): a modal on
/// its scrim, a dialog, a popover that needs a route of its own.
///
/// Its page comes in through [AppearTransition] over `enter`, rising 4 px,
/// and leaves over `exit`; the barrier fades on the same clock and the same
/// curve. Under reduced motion only the fades stay. The route owns neither a
/// duration nor a curve: both come from [spec].
class AppearRoute<T> extends PopupRoute<T> {
  AppearRoute({
    required this.builder,
    required this.spec,
    this.barrierColor,
    this.barrierDismissible = false,
    this.barrierLabel,
    this.themes,
    super.settings,
    super.traversalEdgeBehavior,
  });

  /// Builds the page, laid out over the whole window.
  final WidgetBuilder builder;

  /// The motion of the context that opened the route.
  final MotionSpec spec;

  /// The themes of the context that opened the route, which the page keeps
  /// when the route sits on a navigator higher up.
  final CapturedThemes? themes;

  @override
  final Color? barrierColor;

  @override
  final bool barrierDismissible;

  @override
  final String? barrierLabel;

  @override
  Duration get transitionDuration => spec.duration(MotionKind.appear);

  @override
  Duration get reverseTransitionDuration => spec.duration(MotionKind.leave);

  @override
  Curve get barrierCurve => spec.curve;

  @override
  AnimationController createAnimationController() => AnimationController(
    duration: transitionDuration,
    reverseDuration: reverseTransitionDuration,
    debugLabel: debugLabel,
    vsync: navigator!,
    // Flutter shortens a normal controller to almost nothing when the
    // platform disables animations; a fade stays under reduced motion
    // (`00` §13), so this one keeps its duration.
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final page = Builder(builder: builder);
    return AppearTransition.driven(
      animation: animation,
      child: themes?.wrap(page) ?? page,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
