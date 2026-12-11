import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/category_display.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/category_label.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../l10n/app_localizations.dart';
import '../application/categories_controller.dart';
import '../domain/category.dart';
import 'category_color.dart';
import 'category_labels.dart';

/// What the user confirmed: delete, and move everything filed under the
/// category to `replacementId`, or unfile it when that is `null`.
typedef CategoryDeleteChoice = ({String? replacementId});

/// « Supprimer la catégorie « … » ? » (`08-categories-rules.md` §Other
/// modals), 480 px: « Reclasser les transactions dans » offers a replacement,
/// « Aucune (à vérifier) » by default, and the lead says what happens with
/// the choice made. Resolves to the choice only on an explicit yes, `null`
/// when cancelled.
///
/// Shared by the tree's menu and the edit modal, which each run the delete
/// and handle the failure in their own place: a toast over the panel, a
/// banner inside the modal.
Future<CategoryDeleteChoice?> confirmCategoryDelete(
  BuildContext context,
  AppCategory category,
) {
  return showAppModal<CategoryDeleteChoice>(
    context: context,
    builder: (_) => _CategoryDeleteModal(category: category),
  );
}

class _CategoryDeleteModal extends ConsumerStatefulWidget {
  const _CategoryDeleteModal({required this.category});

  final AppCategory category;

  @override
  ConsumerState<_CategoryDeleteModal> createState() =>
      _CategoryDeleteModalState();
}

class _CategoryDeleteModalState extends ConsumerState<_CategoryDeleteModal> {
  String? _replacementId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final catalog =
        ref.watch(categoriesControllerProvider).value ?? const <AppCategory>[];
    final deleted = widget.category.id;
    // The category and its subcategories go, so neither can take the rows.
    final choices = [
      for (final candidate in catalog)
        if (candidate.id != deleted && candidate.parentId != deleted) candidate,
    ];
    final replacement = choices
        .where((candidate) => candidate.id == _replacementId)
        .firstOrNull;

    return AppModal(
      key: const Key('categoryDeleteModal'),
      title: l10n.categoryDeleteConfirmTitle(
        localizedCategoryName(l10n, widget.category.name),
      ),
      width: AppCategoriesPanel.categoryFormWidth,
      kind: AppModalKind.destructive,
      subtitle: Text(
        replacement == null
            ? l10n.categoryDeleteConfirmLead
            : l10n.categoryDeleteConfirmLeadMove(
                categoryPath(l10n, replacement, catalog),
              ),
      ),
      actions: [
        const AppModalCancel(key: Key('categoryDeleteCancel')),
        AppButton(
          key: const Key('categoryDeleteConfirmButton'),
          label: l10n.categoryDelete,
          variant: AppButtonVariant.destructive,
          onPressed: () => Navigator.of(
            context,
          ).pop<CategoryDeleteChoice>((replacementId: replacement?.id)),
        ),
      ],
      child: LabeledField(
        label: l10n.categoryDeleteReplacementLabel,
        child: AppSelect<String?>(
          key: const Key('categoryDeleteReplacement'),
          value: replacement?.id,
          onChanged: (value) => setState(() => _replacementId = value),
          items: [
            AppSelectItem(
              value: null,
              label: l10n.categoryDeleteReplacementNone,
            ),
            for (final candidate in choices)
              AppSelectItem(
                value: candidate.id,
                label: categoryPath(l10n, candidate, catalog),
                leading: _CategoryDot(category: candidate),
              ),
          ],
        ),
      ),
    );
  }
}

/// The category label's 8 px dot (radius 2) in the category hue, before the
/// name in the select (`00` §7).
class _CategoryDot extends StatelessWidget {
  const _CategoryDot({required this.category});

  final AppCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: CategoryLabel.dotSize,
      height: CategoryLabel.dotSize,
      decoration: BoxDecoration(
        color: context.categoryColors.forSlot(categorySlot(category)),
        borderRadius: BorderRadius.circular(AppRadii.bar),
      ),
    );
  }
}
