import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/category_display.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/category_glyph.dart';
import '../../../core/widgets/category_label.dart';
import '../../../core/widgets/focus_tap.dart';
import '../../../core/widgets/motion/measure_tween.dart';
import '../../../core/widgets/note_line.dart';
import '../../../core/widgets/section_heading.dart';
import '../../../l10n/app_localizations.dart';
import '../../categories/categories.dart';
import '../domain/dashboard_summary.dart';

/// « Dépenses par catégorie » (`docs/design/04-dashboard.md` §3a): the
/// month's total on the heading line, then ranked bars, one 30 px row per
/// top-level category, largest first, each led by its glyph in the hue slot
/// the API returns for it. No row borders. A month without spending shows the note « Aucune
/// dépense ce mois. ».
class CategorySpending extends ConsumerWidget {
  const CategorySpending({
    super.key,
    required this.summary,
    required this.onCategoryTap,
  });

  final DashboardSummary summary;

  /// Opens Transactions on the row's category; `null` for « Autres ».
  final void Function(String? categoryId) onCategoryTap;

  /// The row and its columns (`04` §3a).
  static const rowHeight = 30.0;
  static const labelWidth = 130.0;
  static const amountWidth = 90.0;
  static const shareWidth = 56.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final rows = summary.rankedSpending;
    // The breakdown carries no icon: the catalog has it.
    final categories = ref.watch(categoriesByIdProvider);

    return Column(
      key: const Key('dashboardCategorySpending'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: l10n.dashboardCategoryBreakdownTitle,
          trailing: rows.isEmpty
              ? null
              : AmountText(
                  key: const Key('dashboardCategoryTotal'),
                  amountMinor: summary.expenseMinor,
                  currency: summary.currency,
                  colorize: false,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (rows.isEmpty)
          NoteLine(
            key: const Key('dashboardCategoryEmpty'),
            text: l10n.dashboardCategoryNoSpending,
          )
        else
          for (final row in rows)
            _SpendingRowView(
              // One row per category, so a month change finds each
              // category's bar where it was and travels it from there; a
              // category new to the list just appears (`00` §13).
              key: ValueKey(switch (row.category) {
                null => 'others',
                final category => category.categoryId ?? 'uncategorized',
              }),
              row: row,
              icon: categories[row.category?.categoryId]?.icon ?? '',
              currency: summary.currency,
              onTap: () => onCategoryTap(row.category?.categoryId),
            ),
      ],
    );
  }
}

class _SpendingRowView extends StatefulWidget {
  const _SpendingRowView({
    super.key,
    required this.row,
    required this.icon,
    required this.currency,
    required this.onTap,
  });

  final SpendingRow row;

  /// The category's stored icon key, empty while the catalog loads or for
  /// « Autres », whose glyph is the bucket's.
  final String icon;
  final String currency;
  final VoidCallback onTap;

  @override
  State<_SpendingRowView> createState() => _SpendingRowViewState();
}

class _SpendingRowViewState extends State<_SpendingRowView> {
  /// Hover ephemera, not panel state.
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final formats = AppFormats.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final row = widget.row;
    final category = row.category;
    // « Autres » folds several categories, so it takes the neutral slot.
    final slot = category == null
        ? CategorySlot.cat0
        : CategorySlot.fromWire(category.hue);
    final label = switch (category) {
      null => CategoryLabel.slotted(
        label: l10n.dashboardCategoryOthers,
        slot: slot,
        glyph: CategoryGlyph(icon: '', name: '', kind: 'expense', slot: slot),
      ),
      CategoryBreakdown(categoryId: null) => CategoryLabel.uncategorized(
        label: localizedCategoryName(l10n, category.name),
      ),
      _ => CategoryLabel.slotted(
        label: localizedCategoryName(l10n, category.name),
        slot: slot,
        glyph: CategoryGlyph(
          icon: widget.icon,
          name: category.name,
          kind: 'expense',
          slot: slot,
        ),
      ),
    };

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: FocusTap(
        onTap: widget.onTap,
        // Square ring, like a table row: the row has no corners.
        radius: 0,
        child: Semantics(
          button: true,
          child: Container(
            key: Key(
              'dashboardSpendingRow-${category?.categoryId ?? 'others'}',
            ),
            height: CategorySpending.rowHeight,
            // Always decorated: a null `color` would drop a widget level and
            // replay the bar's growth on hover.
            decoration: BoxDecoration(color: _hovered ? colors.hover : null),
            child: Row(
              children: [
                SizedBox(
                  width: CategorySpending.labelWidth,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: label,
                  ),
                ),
                const SizedBox(width: AppSpacing.smPlus),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    // The bar grows when the panel opens and travels on a
                    // month change while the amount and the share beside it
                    // change at once (`00` §13).
                    child: MeasureTween<double>(
                      value: row.barFraction,
                      from: 0,
                      child: Container(
                        key: const Key('dashboardSpendingBar'),
                        height: _barHeight,
                        decoration: BoxDecoration(
                          color: context.categoryColors.forSlot(slot),
                          borderRadius: BorderRadius.circular(
                            AppChart.barRadius,
                          ),
                        ),
                      ),
                      builder: (context, fraction, bar) => FractionallySizedBox(
                        widthFactor: fraction,
                        child: bar,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: CategorySpending.amountWidth,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: AmountText(
                      amountMinor: row.amountMinor,
                      currency: widget.currency,
                      colorize: false,
                      maxLines: 1,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                ),
                SizedBox(
                  width: CategorySpending.shareWidth,
                  child: Text(
                    // `pct` is a share of 100: « 42,9 % ».
                    formats.ratioPercent(row.pct / 100, digits: 1),
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    style: tabularNumberStyle(
                      textTheme.bodyMedium!,
                    ).copyWith(color: colors.textTertiary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ranked bars are 6 px tall (`00` §9).
const _barHeight = 6.0;
