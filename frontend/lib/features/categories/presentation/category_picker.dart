import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_400.dart';

import '../../../core/l10n/category_display.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_popover.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/category_glyph.dart';
import '../../../core/widgets/category_label.dart';
import '../../../core/widgets/focus_ring.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/inline_banner.dart';
import '../../../core/widgets/picker_search_field.dart';
import '../../../l10n/app_localizations.dart';
import '../application/categories_controller.dart';
import '../domain/category_lineage.dart';

/// Opens the category picker under [anchorContext]'s widget
/// (`docs/design/07-transactions.md` §Category picker): a 230 px popover with
/// the « Changer de catégorie » search field (the shared 32 px
/// [PickerSearchField]), then every category and
/// subcategory as a category label, a `check` on the current one. Choosing
/// one closes it and saves it through [onSelect]; a refusal is worded by
/// [describeError] in a toast, since the picker has no banner.
///
/// Shared by the transactions and the subscriptions panels; the caller owns
/// the write.
///
/// Assigning only. « Toujours catégoriser ainsi » is a rule form of its own
/// (`rules/presentation/always_categorize_modal.dart`), because a rule needs a field, a condition
/// and a pattern the user can see and change.
Future<void> showCategoryPicker(
  BuildContext anchorContext, {
  required String? currentCategoryId,
  required Future<void> Function(String categoryId) onSelect,
  required String Function(Object error) describeError,
}) async {
  await showAppPopover<void>(
    anchorContext: anchorContext,
    width: AppTransactions.pickerWidth,
    builder: (_) => _CategoryPickerBody(
      currentCategoryId: currentCategoryId,
      onSelect: onSelect,
      describeError: describeError,
    ),
  );
}

class _CategoryPickerBody extends ConsumerStatefulWidget {
  const _CategoryPickerBody({
    required this.currentCategoryId,
    required this.onSelect,
    required this.describeError,
  });

  final String? currentCategoryId;
  final Future<void> Function(String categoryId) onSelect;
  final String Function(Object error) describeError;

  @override
  ConsumerState<_CategoryPickerBody> createState() =>
      _CategoryPickerBodyState();
}

class _CategoryPickerBodyState extends ConsumerState<_CategoryPickerBody>
    with FormSession<_CategoryPickerBody, Never> {
  String _query = '';

  /// A popover, not a form: the session only guards the one write, and a
  /// refusal is a toast since the picker has no banner.
  Future<void> _select(String categoryId) {
    return perform<void>(
      () => widget.onSelect(categoryId),
      onError: (error) {
        if (!mounted) return;
        showAppToast(
          context,
          title: widget.describeError(error),
          tone: BannerTone.error,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final categoriesAsync = ref.watch(categoriesControllerProvider);
    final note = textTheme.bodySmall?.copyWith(color: colors.textSecondary);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerSearchField(
          fieldKey: const Key('categoryPickerSearchField'),
          hint: l10n.categoryPickerSearchHint,
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: AppSpacing.xs),
        ConstrainedBox(
          constraints: const BoxConstraints(
            maxHeight: AppTransactions.pickerListHeight,
          ),
          child: switch (categoriesAsync) {
            AsyncData(:final value) => _CategoryList(
              entries: _filter(l10n, pickerOrder(value)),
              currentCategoryId: widget.currentCategoryId,
              isSaving: busy,
              onSelect: _select,
            ),
            AsyncError() => Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(l10n.categoryPickerLoadError, style: note),
            ),
            _ => const Padding(
              padding: EdgeInsets.all(AppSpacing.sm),
              child: Center(
                child: SizedBox.square(
                  dimension: AppSizes.iconSmall,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
              ),
            ),
          },
        ),
      ],
    );
  }

  /// Keeps the entries whose category or subcategory name holds the query.
  List<CategoryLineage> _filter(
    AppLocalizations l10n,
    List<CategoryLineage> entries,
  ) {
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) return entries;
    bool hit(String name) =>
        localizedCategoryName(l10n, name).toLowerCase().contains(needle);
    return [
      for (final entry in entries)
        if (hit(entry.top.name) || (entry.sub != null && hit(entry.sub!.name)))
          entry,
    ];
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({
    required this.entries,
    required this.currentCategoryId,
    required this.isSaving,
    required this.onSelect,
  });

  final List<CategoryLineage> entries;
  final String? currentCategoryId;
  final bool isSaving;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Text(
          l10n.categoryPickerEmpty,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.colors.textSecondary),
        ),
      );
    }

    return ListView.builder(
      key: const Key('categoryPickerList'),
      shrinkWrap: true,
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final category = entry.sub ?? entry.top;
        return _PickerItem(
          key: Key('categoryPickerItem-${category.id}'),
          lineage: entry,
          selected: category.id == currentCategoryId,
          onTap: isSaving ? null : () => onSelect(category.id),
        );
      },
    );
  }
}

/// One 28 px item of the popover (`00` §7 Popover): radius 4, `hover` under
/// the pointer, a 14 px `check` on the current category.
class _PickerItem extends StatefulWidget {
  const _PickerItem({
    super.key,
    required this.lineage,
    required this.selected,
    required this.onTap,
  });

  final CategoryLineage lineage;
  final bool selected;
  final VoidCallback? onTap;

  @override
  State<_PickerItem> createState() => _PickerItemState();
}

class _PickerItemState extends State<_PickerItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final top = widget.lineage.top;
    final sub = widget.lineage.sub;
    final slot = CategorySlot.fromWire(top.color);

    return FocusableActionDetector(
      enabled: widget.onTap != null,
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (value) => setState(() => _hovered = value),
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: FocusRing(
          focused: _focused,
          radius: AppRadii.item,
          child: Container(
            height: AppSizes.popoverItem,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            decoration: BoxDecoration(
              color: _hovered ? colors.hover : null,
              borderRadius: BorderRadius.circular(AppRadii.item),
            ),
            child: Row(
              children: [
                Expanded(
                  child: CategoryLabel.slotted(
                    label: localizedCategoryName(l10n, top.name),
                    slot: slot,
                    glyph: CategoryGlyph(
                      key: const Key('categoryPickerGlyph'),
                      icon: (sub ?? top).icon,
                      name: (sub ?? top).name,
                      kind: (sub ?? top).kind,
                      slot: slot,
                    ),
                    subcategory: sub == null
                        ? null
                        : localizedCategoryName(l10n, sub.name),
                  ),
                ),
                if (widget.selected) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    LucideIcons400.check,
                    key: const Key('categoryPickerCheck'),
                    size: AppSizes.iconSmall,
                    color: colors.text,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
