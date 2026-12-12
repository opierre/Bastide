import 'package:flutter/widgets.dart';

import 'focus_ring.dart';

/// A tap target a keyboard reaches too: in the Tab order, ringed on keyboard
/// focus (`docs/design/00-design-system.md` §6) and activated with `Enter` or
/// `Space`, like a tap. A `null` [onTap] leaves [child] inert and out of the
/// Tab order. Hover and cursor stay with the caller.
class FocusTap extends StatefulWidget {
  const FocusTap({
    super.key,
    required this.onTap,
    required this.radius,
    required this.child,
  });

  final VoidCallback? onTap;

  /// The corner radius the focus ring follows.
  final double radius;
  final Widget child;

  @override
  State<FocusTap> createState() => _FocusTapState();
}

class _FocusTapState extends State<FocusTap> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      enabled: widget.onTap != null,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: FocusRing(
          focused: _focused,
          radius: widget.radius,
          child: widget.child,
        ),
      ),
    );
  }
}
