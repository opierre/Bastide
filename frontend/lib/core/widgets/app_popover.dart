import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'app_menu.dart';
import 'motion/appear_route.dart';

/// The popover and menu of `docs/design/00-design-system.md` §7: `surface`,
/// 1 px `lineStrong`, radius 8, `shadow`, padding 4; items 28 px, radius 4,
/// `hover` on hover, a 14 px `check` on the selected one.
///
/// [AppPopover] is the box itself; an anchored menu is an `AppMenuAnchor`
/// (`app_menu.dart`), whose rows are [AppMenuItem]s, and a popover that needs
/// a route of its own opens through `showAppPopover`.
class AppPopover extends StatelessWidget {
  const AppPopover({super.key, required this.child, this.width});

  final Widget child;
  final double? width;

  /// A menu's height, past which its rows scroll.
  static const menuMaxHeight = 320.0;

  /// The ground of a panel whose `lineStrong` edge is drawn over it by
  /// [edge] rather than inside it, so its content sits exactly 4 px in.
  static BoxDecoration ground(AppColors colors) => BoxDecoration(
    color: colors.surface,
    borderRadius: BorderRadius.circular(AppRadii.container),
    boxShadow: colors.shadow,
  );

  /// The 1 px `lineStrong` edge drawn over [ground].
  static BoxDecoration edge(AppColors colors) => BoxDecoration(
    borderRadius: BorderRadius.circular(AppRadii.container),
    border: Border.all(color: colors.lineStrong),
  );

  /// The box itself, for a popover a widget lays out on its own.
  static BoxDecoration decoration(AppColors colors) => BoxDecoration(
    color: colors.surface,
    borderRadius: BorderRadius.circular(AppRadii.container),
    border: Border.all(color: colors.lineStrong),
    boxShadow: colors.shadow,
  );

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(AppSpacing.xs),
    decoration: decoration(context.colors),
    child: child,
  );
}

/// Opens a popover of [width] under [anchorContext]'s widget, on a route of
/// its own: for a popover that holds a field and a list rather than menu
/// rows (the category picker). It drops [offset] under the anchor, or rises
/// above it, in the popover box, and appears and leaves like a menu through
/// an [AppearRoute] (`00` §13). A click outside or Escape closes it; the
/// content closes it with `Navigator.pop`.
Future<T?> showAppPopover<T>({
  required BuildContext anchorContext,
  required double width,
  required WidgetBuilder builder,
  Offset offset = const Offset(0, AppSpacing.xs),
}) {
  final navigator = Navigator.of(anchorContext);
  final anchorBox = anchorContext.findRenderObject()! as RenderBox;
  final overlayBox =
      navigator.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = MatrixUtils.transformRect(
    anchorBox.getTransformTo(overlayBox),
    Offset.zero & anchorBox.size,
  );
  final textDirection = Directionality.of(anchorContext);
  return navigator.push(
    AppearRoute<T>(
      spec: MotionSpec.of(anchorContext),
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(
        anchorContext,
      ).modalBarrierDismissLabel,
      themes: InheritedTheme.capture(
        from: anchorContext,
        to: navigator.context,
      ),
      builder: (context) {
        final colors = context.colors;
        return CustomSingleChildLayout(
          delegate: PopoverLayout(
            anchor: anchor,
            offset: offset,
            textDirection: textDirection,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              key: const Key('appPopoverPanel'),
              width: width,
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: AppPopover.ground(colors),
              foregroundDecoration: AppPopover.edge(colors),
              child: Builder(builder: builder),
            ),
          ),
        );
      },
    ),
  );
}

/// One 28 px row of an `AppMenuAnchor` menu. It is a [MenuItemButton], so
/// the menu's keyboard navigation reaches it; choosing it closes the menu,
/// submenus included, then runs [onPressed].
class AppMenuItem extends StatelessWidget {
  const AppMenuItem({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.leading,
    this.subtitle,
    this.detail,
    this.mono = false,
    this.width,
    this.destructive = false,
    this.submenu = false,
    this.onHover,
  });

  final String label;

  /// `null` disables the item.
  final VoidCallback? onPressed;

  /// Draws the trailing `check`.
  final bool selected;

  /// A 14 px icon or a small monogram before the label.
  final Widget? leading;

  /// A second line, for a choice that needs one (a property's address).
  final String? subtitle;

  /// Text after the label in `textTertiary` (a transaction's date and amount).
  final String? detail;

  /// Sets the label in Geist Mono: a raw bank label.
  final bool mono;

  /// The row's width; a [MenuAnchor] panel sizes itself to its widest row, so
  /// giving every row the anchor's width lines the menu up with its field.
  final double? width;

  /// `negative` label, for « Supprimer » in an overflow menu.
  final bool destructive;

  /// The row opens a submenu (`AppSubmenuItem`): a trailing `chevron-right`,
  /// and choosing it leaves the menu open.
  final bool submenu;

  /// Called when the pointer enters or leaves the row.
  final ValueChanged<bool>? onHover;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final foreground = destructive ? colors.negative : colors.text;
    final action = onPressed;

    return SizedBox(
      width: width,
      child: MenuItemButton(
        // A row of a vertical menu: its label is laid out within the row's
        // width rather than at its own.
        overflowAxis: Axis.vertical,
        onHover: onHover,
        // [MenuItemButton] runs this once the frame is drawn; the menu then
        // closes, and the focus it gave back is settled before the action
        // looks at it (a modal remembers what to refocus).
        onPressed: action == null
            ? null
            : () {
                if (!submenu) {
                  AppMenuAnchor.closeAll(context);
                  FocusManager.instance.applyFocusChangesIfNeeded();
                }
                action();
              },
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(0, AppSizes.popoverItem),
          ),
          // Desktop rows: no padded touch target, no density adjustment.
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadii.item)),
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)
                ? colors.hover
                : Colors.transparent,
          ),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStatePropertyAll(foreground),
          iconColor: WidgetStatePropertyAll(colors.textSecondary),
          iconSize: const WidgetStatePropertyAll(AppSizes.iconSmall),
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: AppSpacing.sm),
            ],
            // A menu button lays its child out at unbounded width, so the
            // label only fills the row when the row has a width to fill.
            Flexible(
              fit: width == null ? FlexFit.loose : FlexFit.tight,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: subtitle == null ? 0 : AppSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppSelectLabel(
                      label: label,
                      detail: detail,
                      mono: mono,
                      color: foreground,
                    ),
                    if (subtitle case final subtitle?)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (selected) ...[
              const SizedBox(width: AppSpacing.sm),
              Icon(
                FluentIcons.checkmark_16_regular,
                key: const Key('appMenuItemCheck'),
                size: AppSizes.iconSmall,
                color: colors.text,
              ),
            ],
            if (submenu) ...[
              const SizedBox(width: AppSpacing.sm),
              Icon(
                FluentIcons.chevron_right_16_regular,
                size: AppSizes.iconSmall,
                color: colors.textTertiary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A choice's label on one line, ellipsized: in Geist Mono when [mono] (a
/// raw bank label), then [detail] 6 px after it in `textTertiary`. Shared by
/// the closed [AppMenuItem] row and the closed select.
class AppSelectLabel extends StatelessWidget {
  const AppSelectLabel({
    super.key,
    required this.label,
    this.detail,
    this.mono = false,
    this.color,
  });

  final String label;
  final String? detail;
  final bool mono;

  /// The label's colour; `text` by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final body = Theme.of(context).textTheme.bodyMedium;
    final labelStyle = (mono ? context.textStyles.mono : body)?.copyWith(
      color: color ?? colors.text,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: label, style: labelStyle),
          if (detail case final detail?) ...[
            const WidgetSpan(child: SizedBox(width: AppSpacing.xsPlus)),
            TextSpan(
              text: detail,
              style: body?.copyWith(color: colors.textTertiary),
            ),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: body,
    );
  }
}
