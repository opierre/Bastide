import 'package:flutter/material.dart';

import '../l10n/category_display.dart';
import '../theme/tokens.dart';
import 'category_icons.dart';
import 'app_icon.dart';

/// A category's glyph in its hue, 16 px: what leads each entry of a category
/// menu (`docs/design/00-design-system.md` §7 Category label).
///
/// Draws the stored [icon] key; a key the app doesn't know falls back to the
/// glyph of the category's bucket, found from its [name] and [kind].
class CategoryGlyph extends StatelessWidget {
  const CategoryGlyph({
    super.key,
    required this.icon,
    required this.name,
    required this.kind,
    required this.slot,
  });

  final String icon;
  final String name;
  final String kind;
  final CategorySlot slot;

  @override
  Widget build(BuildContext context) {
    final key =
        CategoryIcons.resolveKey(icon) ??
        CategoryIcons.slugKeys[categorySlugFor(name: name, kind: kind)];
    return AppIcon(
      CategoryIcons.forKey(key),
      size: AppSizes.iconSmall,
      color: context.categoryColors.forSlot(slot),
    );
  }
}
