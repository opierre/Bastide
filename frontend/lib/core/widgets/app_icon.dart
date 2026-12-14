import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'app_icons.dart';

export 'app_icons.dart';

/// An icon of the Bastide set, drawn from the master made for its size
/// (`docs/design/00-design-system.md` §10).
///
/// Each icon is drawn three times, at 20, 16 and 14 px, every stroke on that
/// size's pixel grid; [Icon] would scale one drawing to every size and blur it.
/// Takes the same [icon], [size] and [color] as [Icon]: a null [icon] draws
/// nothing, a null [size] reads the ambient [IconTheme], as buttons set it.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final size = this.size ?? IconTheme.of(context).size ?? AppSizes.icon;
    final icon = this.icon;
    return Icon(
      icon != null && icon.fontFamily == AppIcons.plus.fontFamily
          ? AppIcons.forSize(icon, size)
          : icon,
      size: size,
      color: color,
      semanticLabel: semanticLabel,
    );
  }
}
