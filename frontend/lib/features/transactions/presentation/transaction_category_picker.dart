import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../categories/categories.dart';
import '../application/transactions_controller.dart';
import '../domain/transaction.dart';
import 'transaction_error_localizer.dart';

/// Opens the shared category picker on [transaction]: choosing a category
/// files the operation under it.
Future<void> showTransactionCategoryPicker(
  BuildContext anchorContext,
  WidgetRef ref, {
  required Transaction transaction,
}) {
  final l10n = AppLocalizations.of(anchorContext)!;
  return showCategoryPicker(
    anchorContext,
    currentCategoryId: transaction.category?.id,
    onSelect: (categoryId) => ref
        .read(transactionsControllerProvider.notifier)
        .updateCategory(transaction, categoryId),
    describeError: (error) => localizeTransactionError(l10n, error),
  );
}
