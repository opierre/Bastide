import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'motion/appear_transition.dart';

/// A tooltip in the box of the theme's [TooltipThemeData] (`surface`, 1 px
/// `lineStrong`, radius 8, `shadow`, 12 px `text`), shown after the theme's
/// 500 ms wait under a hovering pointer.
///
/// It appears and leaves through [AppearTransition] (`00` §13): a fade and
/// 4 px of travel over `enter`, out over `exit`, only the fade under reduced
/// motion. Material's [Tooltip] runs its own 150 ms fade on its own curve,
/// with a controller Flutter shortens under the platform's « reduce motion »
/// setting, so the app draws its own. One tooltip shows at a time; a click
/// anywhere puts it away.
///
/// A null or empty [message] draws [child] alone.
class AppTooltip extends StatefulWidget {
  const AppTooltip({
    super.key,
    required this.message,
    this.excludeFromSemantics = false,
    required this.child,
  });

  final String? message;

  /// Leaves the message out of the semantics tree, for a child that already
  /// says the same in its own label.
  final bool excludeFromSemantics;

  final Widget child;

  @override
  State<AppTooltip> createState() => _AppTooltipState();
}

class _AppTooltipState extends State<AppTooltip> {
  /// The tooltip on screen, if any: showing another puts it away.
  static _AppTooltipState? _current;

  final _portal = OverlayPortalController(debugLabel: 'AppTooltip');
  Timer? _timer;
  bool _visible = false;
  bool _listening = false;

  @override
  void dispose() {
    _timer?.cancel();
    _stopListening();
    if (_current == this) _current = null;
    super.dispose();
  }

  void _onEnter(PointerEnterEvent event) {
    _timer?.cancel();
    if (_visible) return;
    _timer = Timer(
      TooltipTheme.of(context).waitDuration ?? Duration.zero,
      _show,
    );
  }

  void _onExit(PointerExitEvent event) {
    _timer?.cancel();
    if (!_visible) return;
    _timer = Timer(
      TooltipTheme.of(context).exitDuration ?? Duration.zero,
      _hide,
    );
  }

  void _show() {
    if (!mounted) return;
    final current = _current;
    if (current != null && current != this) current._hide();
    _current = this;
    if (!_listening) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
      _listening = true;
    }
    setState(() => _visible = true);
    _portal.show();
  }

  void _hide() {
    _timer?.cancel();
    if (!mounted || !_visible) return;
    setState(() => _visible = false);
  }

  /// Once the tooltip has faded out.
  void _onHidden() {
    if (!mounted) return;
    _portal.hide();
    _stopListening();
    if (_current == this) _current = null;
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _hide();
  }

  void _stopListening() {
    if (!_listening) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _listening = false;
  }

  Widget _buildTooltip(BuildContext context, OverlayChildLayoutInfo info) {
    final theme = TooltipTheme.of(context);
    final target = MatrixUtils.transformPoint(
      info.childPaintTransform,
      info.childSize.center(Offset.zero),
    );
    final box = ConstrainedBox(
      constraints: theme.constraints ?? const BoxConstraints(),
      child: DefaultTextStyle.merge(
        style: theme.textStyle,
        child: Container(
          key: const Key('appTooltip'),
          decoration: theme.decoration,
          padding: theme.padding,
          margin: theme.margin,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              widget.message!,
              textAlign: theme.textAlign ?? TextAlign.start,
            ),
          ),
        ),
      ),
    );
    return IgnorePointer(
      child: CustomSingleChildLayout(
        delegate: _TooltipLayout(
          target: target,
          verticalOffset: theme.verticalOffset ?? 0,
          preferBelow: theme.preferBelow ?? true,
        ),
        child: AppearTransition(
          visible: _visible,
          onHidden: _onHidden,
          child: box,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    if (message == null || message.isEmpty) return widget.child;
    Widget result = OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: _buildTooltip,
      child: MouseRegion(
        onEnter: _onEnter,
        onExit: _onExit,
        // A press before the wait is over cancels the tooltip.
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _hide(),
          child: widget.child,
        ),
      ),
    );
    if (!widget.excludeFromSemantics) {
      result = Semantics(tooltip: message, child: result);
    }
    return result;
  }
}

/// Above or below the target's centre, [verticalOffset] away, as Material
/// places a tooltip.
class _TooltipLayout extends SingleChildLayoutDelegate {
  const _TooltipLayout({
    required this.target,
    required this.verticalOffset,
    required this.preferBelow,
  });

  final Offset target;
  final double verticalOffset;
  final bool preferBelow;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => positionDependentBox(
    size: size,
    childSize: childSize,
    target: target,
    verticalOffset: verticalOffset,
    preferBelow: preferBelow,
  );

  @override
  bool shouldRelayout(_TooltipLayout oldDelegate) =>
      target != oldDelegate.target ||
      verticalOffset != oldDelegate.verticalOffset ||
      preferBelow != oldDelegate.preferBelow;
}
