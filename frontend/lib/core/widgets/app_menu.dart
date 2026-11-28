import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import 'app_popover.dart';
import 'motion/appear_transition.dart';

/// The menu of `docs/design/00-design-system.md` §7 (« Popover and menu »),
/// anchored to the widget that opens it: the select, the overflow menus, the
/// month selector, the user menu.
///
/// Its panel is the popover box (`surface`, 1 px `lineStrong`, radius 8,
/// `shadow`, padding 4). It drops [alignmentOffset] under its anchor, or rises
/// above it when there is no room below, and appears and leaves through
/// [AppearTransition] (`00` §13): a fade and 4 px of travel over `enter`, out
/// over `exit`, only the fade under reduced motion. The panel leaves before
/// the menu reports itself closed through [onClose].
///
/// Built on [RawMenuAnchor] rather than [MenuAnchor], whose panel either pops
/// in and out at once or plays Material's own height-and-stagger animation:
/// neither runs on the motion tokens. Rows are [AppMenuItem]s (a submenu is
/// an [AppSubmenuItem]), which close the whole menu when chosen.
class AppMenuAnchor extends StatefulWidget {
  const AppMenuAnchor({
    super.key,
    this.controller,
    required this.menuChildren,
    this.builder,
    this.child,
    this.onOpen,
    this.onClose,
    this.alignmentOffset = Offset.zero,
    this.maxHeight = AppPopover.menuMaxHeight,
    this.childFocusNode,
  }) : _beside = false;

  /// A submenu: its panel opens beside the row that anchors it.
  const AppMenuAnchor._beside({
    required this.menuChildren,
    required this.builder,
  }) : controller = null,
       childFocusNode = null,
       child = null,
       onOpen = null,
       onClose = null,
       alignmentOffset = Offset.zero,
       maxHeight = AppPopover.menuMaxHeight,
       _beside = true;

  /// Opens and closes the menu; one is made when none is given.
  final MenuController? controller;

  /// The rows of the panel, top to bottom.
  final List<Widget> menuChildren;

  /// Builds the anchor, given the menu's controller.
  final RawMenuAnchorChildBuilder? builder;

  /// The anchor, when it needs no controller (it is passed to [builder]).
  final Widget? child;

  /// Called when the menu opens.
  final VoidCallback? onOpen;

  /// Called once the menu has closed, its panel gone.
  final VoidCallback? onClose;

  /// Where the panel sits from the anchor's bottom-leading corner.
  final Offset alignmentOffset;

  /// The panel's height, past which its rows scroll.
  final double maxHeight;

  /// The anchor's focus node, given focus when the menu opens.
  final FocusNode? childFocusNode;

  final bool _beside;

  /// Closes the menu [context] sits in, with all its submenus.
  static void closeAll(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AppMenuScope>()?.root.close();

  @override
  State<AppMenuAnchor> createState() => _AppMenuAnchorState();
}

class _AppMenuAnchorState extends State<AppMenuAnchor> {
  MenuController? _ownController;
  MenuController get _controller =>
      widget.controller ?? (_ownController ??= MenuController());

  final _scope = FocusScopeNode(debugLabel: 'AppMenuAnchor');

  /// Whether the panel is shown; false while it leaves.
  bool _visible = false;

  /// Removes the panel from the overlay, once it has left.
  VoidCallback? _hide;

  /// Whether the panel has been built since the menu last opened: one closed
  /// before it ever showed has nothing to fade out.
  bool _built = false;

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  void _onOpenRequested(Offset? position, VoidCallback showOverlay) {
    _hide = null;
    _built = false;
    if (!_visible) setState(() => _visible = true);
    showOverlay();
  }

  void _onCloseRequested(VoidCallback hideOverlay) {
    if (!_built) {
      _visible = false;
      return hideOverlay();
    }
    _hide = hideOverlay;
    if (!_visible) return;
    // Focus leaves the rows at once rather than when the panel has gone, so
    // an action chosen from the menu (a modal opening) sees the anchor
    // focused again, as it would once the menu is closed.
    if (_scope.hasFocus) {
      _scope.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    }
    setState(() => _visible = false);
  }

  void _onHidden() {
    final hide = _hide;
    _hide = null;
    if (mounted) hide?.call();
  }

  Widget _buildOverlay(BuildContext context, RawMenuOverlayInfo info) {
    _built = true;
    final panel = TapRegion(
      groupId: info.tapRegionGroupId,
      onTapOutside: (_) => _controller.close(),
      child: FocusScope(
        node: _scope,
        skipTraversal: true,
        child: Actions(
          actions: {DismissIntent: DismissMenuAction(controller: _controller)},
          child: Shortcuts(
            shortcuts: _traversalShortcuts,
            child: AppearTransition(
              visible: _visible,
              onHidden: _onHidden,
              // A leaving panel takes no click and holds no focus.
              child: IgnorePointer(
                ignoring: !_visible,
                child: ExcludeFocus(
                  excluding: !_visible,
                  child: _MenuPanel(
                    maxHeight: widget.maxHeight,
                    children: widget.menuChildren,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return ConstrainedBox(
      constraints: BoxConstraints.loose(info.overlaySize),
      child: CustomSingleChildLayout(
        delegate: PopoverLayout(
          anchor: info.anchorRect,
          offset: widget.alignmentOffset,
          beside: widget._beside,
          textDirection: Directionality.of(context),
        ),
        child: panel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final root =
        context.getInheritedWidgetOfExactType<_AppMenuScope>()?.root ??
        _controller;
    return RawMenuAnchor(
      controller: _controller,
      childFocusNode: widget.childFocusNode,
      onOpen: widget.onOpen,
      onClose: widget.onClose,
      onOpenRequested: _onOpenRequested,
      onCloseRequested: _onCloseRequested,
      overlayBuilder: (context, info) =>
          _AppMenuScope(root: root, child: _buildOverlay(context, info)),
      builder: widget.builder,
      child: widget.child,
    );
  }
}

/// The keys of a menu panel: arrows move between rows, Escape closes.
const _traversalShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
  SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
    TraversalDirection.down,
  ),
  SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
    TraversalDirection.up,
  ),
  SingleActivator(LogicalKeyboardKey.arrowLeft): DirectionalFocusIntent(
    TraversalDirection.left,
  ),
  SingleActivator(LogicalKeyboardKey.arrowRight): DirectionalFocusIntent(
    TraversalDirection.right,
  ),
};

/// Gives every row of a menu, submenus included, the controller of the menu
/// at the top, which a chosen row closes.
class _AppMenuScope extends InheritedWidget {
  const _AppMenuScope({required this.root, required super.child});

  final MenuController root;

  @override
  bool updateShouldNotify(_AppMenuScope oldWidget) => root != oldWidget.root;
}

/// The popover box around the rows: as wide as its widest row, scrolling
/// past [maxHeight].
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({required this.maxHeight, required this.children});

  final double maxHeight;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const radius = BorderRadius.all(Radius.circular(AppRadii.container));
    return Material(
      type: MaterialType.transparency,
      child: Container(
        key: const Key('appMenuPanel'),
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: radius,
          boxShadow: colors.shadow,
        ),
        // Drawn over the edge rather than inside it, so the rows sit 4 px in
        // and a row as wide as the anchor less 8 px lines up with it.
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: colors.lineStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Places a popover from the rect it opens from (`00` §7): under it,
/// [offset] down and its leading edge on the anchor's, or above it when it
/// does not fit below and does above; [beside] it for a submenu, its first
/// row level with the row that opened it. Always [margin] inside the window.
class PopoverLayout extends SingleChildLayoutDelegate {
  const PopoverLayout({
    required this.anchor,
    required this.textDirection,
    this.offset = Offset.zero,
    this.beside = false,
    this.margin = AppSpacing.sm,
  });

  final Rect anchor;
  final TextDirection textDirection;
  final Offset offset;
  final bool beside;
  final double margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(
          math.max(0, constraints.maxWidth - margin * 2),
          math.max(0, constraints.maxHeight - margin * 2),
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final child = childSize;
    final ltr = textDirection == TextDirection.ltr;
    double x;
    double y;
    if (beside) {
      final after = ltr ? anchor.right : anchor.left - child.width;
      final before = ltr ? anchor.left - child.width : anchor.right;
      final fitsAfter = ltr
          ? after + child.width <= size.width - margin
          : after >= margin;
      x = fitsAfter ? after : before;
      // The panel's padding, so its first row is level with the anchor row.
      y = anchor.top - AppSpacing.xs;
    } else {
      x = ltr
          ? anchor.left + offset.dx
          : anchor.right - child.width - offset.dx;
      y = anchor.bottom + offset.dy;
      final above = anchor.top - offset.dy - child.height;
      if (y + child.height > size.height - margin && above >= margin) {
        y = above;
      }
    }
    return Offset(
      x.clamp(margin, math.max(margin, size.width - margin - child.width)),
      y.clamp(margin, math.max(margin, size.height - margin - child.height)),
    );
  }

  @override
  bool shouldRelayout(PopoverLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      textDirection != oldDelegate.textDirection ||
      offset != oldDelegate.offset ||
      beside != oldDelegate.beside ||
      margin != oldDelegate.margin;
}

/// A row of an [AppMenuAnchor] that opens a submenu of [menuChildren] beside
/// it, on hover or when chosen, with a trailing `chevron-right`.
class AppSubmenuItem extends StatelessWidget {
  const AppSubmenuItem({
    super.key,
    required this.label,
    required this.menuChildren,
    this.leading,
  });

  final String label;
  final Widget? leading;
  final List<Widget> menuChildren;

  @override
  Widget build(BuildContext context) => AppMenuAnchor._beside(
    menuChildren: menuChildren,
    builder: (context, controller, _) => AppMenuItem(
      label: label,
      leading: leading,
      submenu: true,
      onHover: (hovered) {
        if (hovered && !controller.isOpen) controller.open();
      },
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}
