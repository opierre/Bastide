import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../theme/tokens.dart';
import 'focus_tap.dart';

/// The link under a list that shows or hides its archived rows: `archive`
/// 14 px + [label] (« 2 objectifs archivés »), 12 `textSecondary`.
///
/// It sizes to its content, so its whole surface is the tap target; set it in
/// an [Align] inside a stretched list.
class ArchivedToggle extends StatelessWidget {
  const ArchivedToggle({
    super.key,
    required this.label,
    required this.open,
    required this.onTap,
  });

  /// The localized label, carrying the count of archived rows.
  final String label;

  /// Whether the archived rows are shown, announced as `expanded`.
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: true,
      expanded: open,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: FocusTap(
          radius: AppRadii.item,
          onTap: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentIcons.archive_16_regular,
                size: AppSizes.iconSmall,
                color: colors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.xsPlus),
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
