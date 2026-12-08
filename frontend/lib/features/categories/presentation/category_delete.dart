import 'package:flutter/material.dart';

import '../../../core/l10n/category_display.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/destructive_confirm.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/category.dart';

/// « Supprimer la catégorie « … » ? » (`08-categories-rules.md` §Other
/// modals), 480 px: the lead says the subcategories go too and their
/// transactions become uncategorized. Resolves `true` only on an explicit
/// yes.
///
/// Shared by the tree's menu and the edit modal, which each run the delete
/// and handle the failure in their own place: a toast over the panel, a
/// banner inside the modal.
Future<bool> confirmCategoryDelete(BuildContext context, AppCategory category) {
  final l10n = AppLocalizations.of(context)!;
  return showDestructiveConfirm(
    context,
    title: l10n.categoryDeleteConfirmTitle(
      localizedCategoryName(l10n, category.name),
    ),
    lead: Text(l10n.categoryDeleteConfirmLead),
    confirmLabel: l10n.categoryDelete,
    width: AppCategoriesPanel.categoryFormWidth,
    modalKey: const Key('categoryDeleteModal'),
    cancelKey: const Key('categoryDeleteCancel'),
    confirmKey: const Key('categoryDeleteConfirmButton'),
  );
}
