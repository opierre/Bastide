import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../core/l10n/formats.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/destructive_confirm.dart';
import '../../../core/widgets/inspector_pane.dart';
import '../../../core/widgets/repere_meter.dart';
import '../../../core/widgets/section_heading.dart';
import '../../../l10n/app_localizations.dart';
import '../application/goals_controller.dart';
import '../domain/goal.dart';
import '../domain/goal_allocation.dart';
import '../../../core/widgets/app_tooltip.dart';
import 'allocation_modal.dart';
import 'goal_banner.dart';
import 'goal_form_modal.dart';
import 'goal_labels.dart';

/// The repère tone of a goal: `muted` archived, `done` reached.
RepereTone goalRepereTone(Goal goal) => goal.isArchived
    ? RepereTone.muted
    : goal.isReached
    ? RepereTone.done
    : RepereTone.normal;

/// The inspector pane of the Objectifs panel (`11-goals.md` §Inspector pane):
/// the banner edge to edge, then the figures with the goal's tool buttons, the
/// repère, and the allocations with « Allouer ».
///
/// An archived goal shows « Désarchiver » in place of « Archiver », no edit,
/// no « Allouer », and no delete action on its allocation rows.
class GoalInspector extends ConsumerWidget {
  const GoalInspector({super.key, required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InspectorPane(
      key: const Key('goalInspector'),
      selection: goal.id,
      header: GoalBanner(goal: goal),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppGoalBanner.contentTop,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      blocks: [
        _Figures(goal: goal),
        _Allocations(goal: goal),
      ],
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final formats = AppFormats.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        formats.money(
                          goal.progressMinor,
                          currency: goal.currency,
                        ),
                        key: Key('goalInspectorSaved-${goal.id}'),
                        style: tabularNumberStyle(textTheme.displayMedium!),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      l10n.goalOfTarget(
                        formats.money(
                          goal.targetMinor,
                          currency: goal.currency,
                        ),
                      ),
                      key: Key('goalInspectorTarget-${goal.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tabularNumberStyle(
                        textTheme.bodyMedium!,
                      ).copyWith(color: colors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _GoalTools(goal: goal),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        RepereMeter(
          key: Key('goalInspectorMeter-${goal.id}'),
          fraction: goal.barFraction,
          tone: goalRepereTone(goal),
          semanticLabel: goalPercentLabel(goal.progressPct, locale),
        ),
        if (!goal.isReached) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.goalDeadlineRemaining(
              goalDeadlineLabel(l10n, locale, goal),
              formats.money(goal.remainingMinor, currency: goal.currency),
            ),
            key: Key('goalInspectorRemaining-${goal.id}'),
            style: tabularNumberStyle(
              textTheme.bodySmall!,
            ).copyWith(color: colors.textTertiary),
          ),
        ],
      ],
    );
  }
}

/// The goal's actions as icon-only tool buttons: edit (`pencil`), archive
/// (`archive`, or `archive-restore` to undo it) and delete (`trash-2`). Each
/// one's label is its tooltip and its accessible name (`00` §6). An archived
/// goal is read-only, so it has no edit; it can still be deleted.
class _GoalTools extends ConsumerWidget {
  const _GoalTools({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(goalsControllerProvider.notifier);

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xsPlus,
      children: [
        if (!goal.isArchived)
          _ToolButton(
            key: const Key('goalEdit'),
            label: l10n.goalEdit,
            icon: FluentIcons.edit_16_regular,
            onPressed: () => showGoalForm(context, initial: goal),
          ),
        goal.isArchived
            ? _ToolButton(
                key: const Key('goalUnarchive'),
                label: l10n.goalUnarchive,
                icon: FluentIcons.archive_arrow_back_16_regular,
                onPressed: () => controller.restore(goal.id),
              )
            : _ToolButton(
                key: const Key('goalArchive'),
                label: l10n.goalArchive,
                icon: FluentIcons.archive_16_regular,
                onPressed: () => controller.archive(goal.id),
              ),
        _ToolButton(
          key: const Key('goalDelete'),
          label: l10n.goalDelete,
          icon: FluentIcons.delete_16_regular,
          // `11-goals.md` §Modals: the lead says the allocations and the
          // image go, that archiving keeps them, and that the accounts stay.
          // A refusal lands in the panel's banner, so the modal closes
          // either way.
          onPressed: () => showDestructiveConfirm(
            context,
            title: l10n.goalDeleteTitle(goal.name),
            lead: Text(l10n.goalDeleteLead, key: const Key('goalDeleteLead')),
            confirmLabel: l10n.goalDeleteSubmit,
            onConfirm: () => controller.delete(goal.id),
            modalKey: const Key('goalDeleteModal'),
            cancelKey: const Key('goalDeleteCancel'),
            confirmKey: const Key('goalDeleteSubmit'),
          ),
        ),
      ],
    );
  }
}

/// A square secondary button showing only its icon, with its label as a
/// tooltip. The button already carries the label as its accessible name, so
/// the tooltip stays out of the semantics tree.
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AppTooltip(
      message: label,
      excludeFromSemantics: true,
      child: AppButton(
        label: label,
        icon: icon,
        iconOnly: true,
        onPressed: onPressed,
      ),
    );
  }
}

class _Allocations extends ConsumerWidget {
  const _Allocations({required this.goal});

  final Goal goal;

  static const _columns = [
    AppTableColumn(label: '', width: 88),
    AppTableColumn(label: ''),
    AppTableColumn(label: '', width: 112, numeric: true),
  ];

  /// The same table with a trailing column for the row's delete action.
  static const _columnsWithAction = [
    ..._columns,
    AppTableColumn(label: '', width: AppSizes.button + AppSpacing.smPlus),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final allocations = ref.watch(goalAllocationsProvider(goal.id));
    final hint = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: context.colors.textTertiary);

    return Column(
      key: Key('goalAllocations-${goal.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: l10n.goalAllocationsTitle,
          trailing: goal.isArchived
              ? null
              : AppButton(
                  key: const Key('goalAllocate'),
                  label: l10n.goalAllocate,
                  icon: FluentIcons.add_16_regular,
                  onPressed: () => showAllocationModal(context, goal: goal),
                ),
        ),
        switch (allocations) {
          AsyncData(:final value) when value.isEmpty => Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              l10n.goalAllocationsEmpty,
              key: const Key('goalAllocationsEmpty'),
              style: hint,
            ),
          ),
          AsyncData(:final value) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final allocation in value)
                _AllocationRow(
                  allocation: allocation,
                  currency: goal.currency,
                  columns: goal.isArchived ? _columns : _columnsWithAction,
                  onDelete: goal.isArchived
                      ? null
                      : () => _confirmDeleteAllocation(
                          context,
                          ref,
                          goal,
                          allocation,
                        ),
                ),
            ],
          ),
          AsyncError() => Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              l10n.goalAllocationsFailed,
              key: const Key('goalAllocationsFailed'),
              style: hint,
            ),
          ),
          _ => const SizedBox(height: AppSizes.tableRow),
        },
      ],
    );
  }
}

/// One ledger line. The delete action shows on hover or keyboard focus only,
/// so the history reads as a plain list until the user reaches for a row.
/// « Supprimer l’allocation du 1er mai 2026 ? » (`11-goals.md` §Modals):
/// the title names the line by its date, the lead names the goal and by how
/// much its saved total moves. A withdrawal is a negative line, so deleting
/// one makes the total go back up: the lead says which way. A refusal lands
/// in the panel's banner, so the modal closes either way.
Future<void> _confirmDeleteAllocation(
  BuildContext context,
  WidgetRef ref,
  Goal goal,
  GoalAllocation allocation,
) {
  final l10n = AppLocalizations.of(context)!;
  final locale = Localizations.localeOf(context).toString();
  final amountMinor = allocation.amountMinor;
  final amount = AppFormats.forLocale(
    locale,
  ).money(amountMinor.abs(), currency: goal.currency);
  final on = allocation.allocatedOn;
  final date = l10n.goalAllocationDeleteDate(
    on.day,
    DateFormat.MMMM(locale).format(on),
    DateFormat.y(locale).format(on),
  );
  return showDestructiveConfirm(
    context,
    title: l10n.goalAllocationDeleteTitle(date),
    lead: Text(
      amountMinor >= 0
          ? l10n.goalAllocationDeleteLeadDown(goal.name, amount)
          : l10n.goalAllocationDeleteLeadUp(goal.name, amount),
      key: const Key('goalAllocationDeleteLead'),
    ),
    confirmLabel: l10n.goalAllocationDeleteSubmit,
    onConfirm: () => ref
        .read(goalsControllerProvider.notifier)
        .deleteAllocation(goal.id, allocation.id),
    modalKey: const Key('goalAllocationDeleteModal'),
    cancelKey: const Key('goalAllocationDeleteCancel'),
    confirmKey: const Key('goalAllocationDeleteSubmit'),
  );
}

class _AllocationRow extends StatefulWidget {
  const _AllocationRow({
    required this.allocation,
    required this.currency,
    required this.columns,
    this.onDelete,
  });

  final GoalAllocation allocation;
  final String currency;
  final List<AppTableColumn> columns;

  /// `null` for an archived goal: its history is read-only.
  final VoidCallback? onDelete;

  @override
  State<_AllocationRow> createState() => _AllocationRowState();
}

class _AllocationRowState extends State<_AllocationRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final allocation = widget.allocation;
    final onDelete = widget.onDelete;

    final row = AppTableRow(
      key: Key('goalAllocationRow-${allocation.id}'),
      columns: widget.columns,
      cells: [
        Text(
          AppFormats.forLocale(locale).numericDate(allocation.allocatedOn),
          maxLines: 1,
          style: tabularNumberStyle(
            textTheme.bodyMedium!,
          ).copyWith(color: colors.textSecondary),
        ),
        Text(
          allocation.note ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        AmountText(
          amountMinor: allocation.amountMinor,
          currency: widget.currency,
          showPositiveSign: true,
          maxLines: 1,
          style: tabularNumberStyle(textTheme.bodyMedium!),
        ),
        if (onDelete != null)
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) => setState(() => _focused = focused),
            // Kept in the tree while hidden so Tab still reaches it.
            child: Opacity(
              opacity: _hovered || _focused ? 1 : 0,
              child: AppButton(
                key: Key('goalAllocationDelete-${allocation.id}'),
                label: l10n.goalAllocationDelete,
                icon: FluentIcons.delete_16_regular,
                iconOnly: true,
                variant: AppButtonVariant.ghost,
                onPressed: onDelete,
              ),
            ),
          ),
      ],
    );
    if (onDelete == null) return row;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: row,
    );
  }
}
