import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../theme/tokens.dart';

/// A note: something to know, not to act on
/// (`docs/design/00-design-system.md` §7). A 14 px `textTertiary` icon and
/// 12 `textSecondary` text, no box. Something the user can act on is an
/// [InlineBanner] instead.
///
/// [singleLine] keeps the text on one line, ended with an ellipsis when it
/// runs out of room, and centres the icon on that line: for a Note set beside
/// a control it must line up with.
class NoteLine extends StatelessWidget {
  const NoteLine({
    super.key,
    required this.text,
    this.icon = FluentIcons.info_16_regular,
    this.singleLine = false,
  });

  final String text;
  final IconData icon;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: colors.textSecondary);

    return Row(
      crossAxisAlignment: singleLine
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          // Centres the icon on the first line of 12 px text.
          padding: singleLine
              ? EdgeInsets.zero
              : const EdgeInsets.only(top: AppSpacing.xxs),
          child: Icon(
            icon,
            size: AppSizes.iconSmall,
            color: colors.textTertiary,
          ),
        ),
        const SizedBox(width: AppSpacing.xsPlus),
        Flexible(
          child: Text(
            text,
            style: style,
            maxLines: singleLine ? 1 : null,
            overflow: singleLine ? TextOverflow.ellipsis : null,
          ),
        ),
      ],
    );
  }
}
