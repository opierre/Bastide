import 'package:flutter/material.dart';

import '../l10n/category_display.dart';
import '../theme/tokens.dart';
import 'category_icons.dart';

/// A category's glyph in its hue, 14 px: what leads each entry of a category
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
    this.size = AppSizes.iconSmall,
  });

  final String icon;
  final String name;
  final String kind;
  final CategorySlot slot;
  final double size;

  @override
  Widget build(BuildContext context) {
    final key =
        CategoryIcons.resolveKey(icon) ??
        CategoryIcons.slugKeys[categorySlugFor(name: name, kind: kind)];
    return Icon(
      CategoryIcons.forKey(key),
      size: size,
      color: context.categoryColors.forSlot(slot),
    );
  }
}
