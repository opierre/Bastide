import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'app_table.dart';
import 'focus_tap.dart';

export 'category_icons.dart';

/// The category label of `docs/design/00-design-system.md` §7: an 8 px
/// square dot (radius 2) in the category hue, then the name in
/// `textSecondary`; a subcategory follows after « › » in `textTertiary`.
/// In a category menu and wherever an operation shows its category a
/// [glyph] takes the dot's place.
///
/// Two other states share the shape:
/// - [CategoryLabel.uncategorized]: « Non catégorisé » in `textTertiary`
///   over a 1 px dashed `lineStrong` underline, no dot, so a row missing its
///   category does not read as belonging to a grey one;
/// - [CategoryLabel.proposed]: an AI proposal, the same label followed by its
///   confidence (« confiance 78 % ») in 12 `textTertiary`. No gauge.
///
/// The hue never colours text (`00` §2.4); the name always sits beside it,
/// so the category is never told by colour alone.
class CategoryLabel extends StatelessWidget {
  const CategoryLabel({
    super.key,
    required this.label,
    required String this.slug,
    this.subcategory,
    this.onTap,
  }) : slot = null,
       glyph = null,
       confidence = null,
       semanticLabel = null;

  /// A category whose hue is its stored [slot] rather than the one its system
  /// [slug] maps to, so a custom category shows the hue it picked.
  const CategoryLabel.slotted({
    super.key,
    required this.label,
    required CategorySlot this.slot,
    this.subcategory,
    this.glyph,
    this.onTap,
  }) : slug = null,
       confidence = null,
       semanticLabel = null;

  /// [label] is the localized « Non catégorisé »; this widget never invents
  /// copy.
  const CategoryLabel.uncategorized({
    super.key,
    required this.label,
    this.onTap,
    this.semanticLabel,
  }) : slug = null,
       slot = null,
       subcategory = null,
       glyph = null,
       confidence = null;

  /// A category the model proposed but did not assign, with its localized
  /// [confidence] caption.
  const CategoryLabel.proposed({
    super.key,
    required this.label,
    required String this.slug,
    required String this.confidence,
    this.subcategory,
    this.onTap,
  }) : slot = null,
       glyph = null,
       semanticLabel = null;

  final String label;

  /// Backend category slug; drives the hue unless [slot] is set. Both `null`
  /// is the uncategorized state.
  final String? slug;

  /// The stored hue slot; wins over [slug] when set.
  final CategorySlot? slot;

  /// The subcategory's localized name, shown after « › ».
  final String? subcategory;

  /// The category's glyph in its hue (`CategoryGlyph`), drawn in place of
  /// the dot in a category menu.
  final Widget? glyph;

  /// The proposal's confidence caption.
  final String? confidence;

  final VoidCallback? onTap;

  /// What a screen reader says for a tappable label in place of its text:
  /// the action it opens, not only the state it shows.
  final String? semanticLabel;

  static const dotSize = 8.0;

  @override
  Widget build(BuildContext context) {
    final label = slug == null && slot == null
        ? _uncategorized(context)
        : _categorized(context);
    if (onTap == null) return label;

    // A node of its own, so the button is not merged into the row around it.
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: FocusTap(
          onTap: onTap,
          radius: AppRadii.item,
          child: semanticLabel == null ? label : ExcludeSemantics(child: label),
        ),
      ),
    );
  }

  Widget _categorized(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final confidence = this.confidence;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        glyph ??
            Container(
              key: const Key('categoryLabelDot'),
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: context.categoryColors.forSlot(
                  slot ?? CategoryColors.slotForSlug(slug),
                ),
                borderRadius: BorderRadius.circular(AppRadii.bar),
              ),
            ),
        const SizedBox(width: AppSpacing.xsPlus),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: label),
                if (subcategory case final sub?)
                  TextSpan(
                    text: ' › $sub',
                    style: TextStyle(color: colors.textTertiary),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // A dimmed table row sets every cell in `textTertiary` (`00` §7).
            style: textTheme.bodyMedium?.copyWith(
              color: AppTableRow.isDimmed(context)
                  ? colors.textTertiary
                  : colors.textSecondary,
            ),
          ),
        ),
        if (confidence != null) ...[
          const SizedBox(width: AppSpacing.xsPlus),
          Text(
            confidence,
            key: const Key('categoryLabelConfidence'),
            maxLines: 1,
            style: textTheme.bodySmall?.copyWith(color: colors.textTertiary),
          ),
        ],
      ],
    );
  }

  Widget _uncategorized(BuildContext context) {
    final colors = context.colors;
    return CustomPaint(
      key: const Key('categoryLabelUnderline'),
      foregroundPainter: _DashedUnderlinePainter(colors.lineStrong),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: colors.textTertiary),
        ),
      ),
    );
  }
}

/// A 1 px dashed line along the bottom edge, in the annotation dash rhythm
/// (5 on, 4 off).
class _DashedUnderlinePainter extends CustomPainter {
  const _DashedUnderlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height - 0.5;
    for (var x = 0.0; x < size.width; x += AppChart.dash + AppChart.dashGap) {
      final end = (x + AppChart.dash).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedUnderlinePainter oldDelegate) =>
      oldDelegate.color != color;
}
