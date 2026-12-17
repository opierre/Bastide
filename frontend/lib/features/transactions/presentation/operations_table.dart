import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/card_display.dart';
import '../../../core/l10n/category_display.dart';
import '../../../core/l10n/formats.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/category_glyph.dart';
import '../../../core/widgets/category_label.dart';
import '../../../core/widgets/institution_avatar.dart';
import '../../../core/widgets/note_line.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/transaction.dart';
import '../../../core/widgets/app_icon.dart';

/// The fixed widths of the operations table's right-hand columns. The date's
/// holds « 28 mars 2026 », the longest, at the « Très grand » text size.
const operationDateColumn = 112.0;
const operationAmountColumn = 136.0;

/// The linked card a row was paid with: its name and, when known, its last
/// digits.
typedef OperationCard = ({String name, String? lastDigits});

/// A short list of operations under a section heading: operation, category,
/// date, amount. A row opens the operation in the transactions panel. Shared by
/// the account detail and the series detail.
///
/// Matched on the value, not the state: a re-read after a category edit
/// elsewhere keeps the rows on screen instead of a skeleton.
class OperationsTable extends StatelessWidget {
  const OperationsTable({
    super.key,
    required this.transactions,
    required this.errorText,
    this.emptyKey,
    this.cards = const {},
  });

  final AsyncValue<List<Transaction>> transactions;

  /// What the error state says, from the caller's own error localizer.
  final String Function(Object error) errorText;

  final Key? emptyKey;

  /// The linked card of each card account id, for rows paid by card.
  final Map<String, OperationCard> cards;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final columns = [
      AppTableColumn(label: l10n.accountDetailColumnOperation, flex: 3),
      AppTableColumn(label: l10n.accountDetailColumnCategory, flex: 2),
      AppTableColumn(
        label: l10n.accountDetailColumnDate,
        width: operationDateColumn,
        numeric: true,
      ),
      AppTableColumn(
        label: l10n.accountDetailColumnAmount,
        width: operationAmountColumn,
        numeric: true,
      ),
    ];

    return switch (transactions) {
      AsyncValue(:final value?) when value.isEmpty => NoteLine(
        key: emptyKey,
        text: l10n.accountDetailNoTransactions,
      ),
      AsyncValue(:final value?) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTableHeader(columns: columns),
          for (final transaction in value)
            _OperationRow(
              transaction: transaction,
              columns: columns,
              card: cards[transaction.accountId],
            ),
        ],
      ),
      AsyncError(:final error) => NoteLine(
        icon: AppIcons.triangleAlert,
        text: errorText(error),
      ),
      _ => SkeletonPulse(
        child: Column(
          children: [
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: SkeletonBlock(height: AppSizes.tableRow / 2),
              ),
          ],
        ),
      ),
    };
  }
}

class _OperationRow extends StatelessWidget {
  const _OperationRow({
    required this.transaction,
    required this.columns,
    required this.card,
  });

  final Transaction transaction;
  final List<AppTableColumn> columns;

  /// The linked card the row was paid with; `null` for the account's own.
  final OperationCard? card;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final label = transaction.merchant?.trim().isNotEmpty ?? false
        ? transaction.merchant!
        : transaction.descriptionClean;
    final category = transaction.category;
    final slot = category == null
        ? null
        : CategoryColors.slotForSlug(
            categorySlugFor(name: category.name, kind: category.kind),
          );
    final card = this.card;

    return AppTableRow(
      key: Key('transactionRow-${transaction.id}'),
      columns: columns,
      onTap: () => context.go(AppRoutes.transaction(transaction.id)),
      // A linked card's purchase names its card under the label.
      twoLines: card != null,
      cells: [
        Row(
          children: [
            InstitutionAvatar(name: label, logo: transaction.logo),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, maxLines: 1),
                  if (card != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          cardRowIcon,
                          key: const Key('transactionRowAccountIcon'),
                          size: AppSizes.iconStatus,
                          color: colors.textTertiary,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            cardRowLabel(l10n, card.name, card.lastDigits),
                            maxLines: 1,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textTertiary,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
        if (category == null)
          CategoryLabel.uncategorized(label: l10n.categoryUncategorized)
        else
          CategoryLabel.slotted(
            label: localizedCategoryName(l10n, category.name),
            slot: slot!,
            // The glyph replaces the dot here, as in the category picker.
            glyph: CategoryGlyph(
              key: const Key('operationCategoryGlyph'),
              icon: category.icon,
              name: category.name,
              kind: category.kind,
              slot: slot,
            ),
          ),
        Text(
          AppFormats.of(context).tableDate(transaction.bookedDate),
          style: tabularNumberStyle(
            textTheme.bodyMedium!,
          ).copyWith(color: colors.textSecondary),
        ),
        AmountText(
          amountMinor: transaction.amountMinor,
          currency: transaction.currency,
          showPositiveSign: true,
          maxLines: 1,
          style: tabularNumberStyle(textTheme.bodyMedium!),
        ),
      ],
    );
  }
}
