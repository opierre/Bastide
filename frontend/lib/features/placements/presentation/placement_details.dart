import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/formats.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_menu.dart';
import '../../../core/widgets/app_popover.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/chart_legend.dart';
import '../../../core/widgets/chart_readout.dart';
import '../../../core/widgets/hairline.dart';
import '../../../core/widgets/institution_avatar.dart';
import '../../../core/widgets/monogram_avatar.dart';
import '../../../core/widgets/note_line.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/repere_meter.dart';
import '../../../core/widgets/section_heading.dart';
import '../../../core/widgets/trend_line.dart';
import '../../../l10n/app_localizations.dart';
import '../application/placements_controller.dart';
import '../domain/investment.dart';
import '../domain/placement_timeline.dart';
import 'close_placement_modal.dart';
import 'delete_placement_modal.dart';
import 'movement_modal.dart';
import 'placement_chart.dart';
import 'placement_form_modal.dart';
import 'placement_labels.dart';
import 'valuation_modal.dart';
import '../../../core/widgets/app_icon.dart';

/// The age repère's scale: 0 to 8 years (`00` §8).
const _ageScaleMonths = 8 * 12;

/// The details of the selected placement (`17-placements.md` §Details),
/// under the list at the panel's full width: one line of header, figures and
/// actions, then the chart and the repères beside the movements. Each of the
/// two columns scrolls on its own.
///
/// A closed placement keeps its history and figures, without the two
/// actions: nothing can be dated after its closing.
class PlacementDetails extends ConsumerWidget {
  const PlacementDetails({super.key, required this.investment});

  final Investment investment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(placementDetailProvider(investment.id));

    return PlacementDetailsFrame(
      key: const Key('placementDetails'),
      header: _Header(investment: investment),
      // Keyed by the placement so another one starts at the top.
      left: _Evolution(
        key: ValueKey('evolution-${investment.id}'),
        investment: investment,
        detail: detail,
      ),
      right: _Movements(
        key: ValueKey('movements-${investment.id}'),
        investment: investment,
        detail: detail,
      ),
    );
  }
}

/// The details' ground and geometry, shared with their loading silhouette:
/// `rail` under a `line` hairline, a header line, two columns.
class PlacementDetailsFrame extends StatelessWidget {
  const PlacementDetailsFrame({
    super.key,
    required this.header,
    required this.left,
    required this.right,
  });

  final Widget header;
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.rail,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageX,
              vertical: AppSpacing.smPlus,
            ),
            child: header,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: left),
                Container(
                  width: AppPlacements.movementsWidth,
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: colors.line)),
                  ),
                  child: right,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Who it is, what it is worth, and what can be done with it, on one line.
class _Header extends StatelessWidget {
  const _Header({required this.investment});

  final Investment investment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final id = investment.id;
    final formats = AppFormats.of(context);
    final value = investment.lastValueMinor;
    final valuedOn = investment.lastValuedOn;
    final gain = investment.unrealisedGainMinor;
    final gainBps = investment.gainBps;
    final closedOn = investment.closedOn;

    return Row(
      children: [
        InstitutionAvatar.institution(
          name: investment.institution,
          size: MonogramAvatar.large,
        ),
        const SizedBox(width: AppSpacing.smPlus),
        Expanded(
          child: Row(
            children: [
              Flexible(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      investment.name,
                      key: Key('placementDetailsName-$id'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineSmall,
                    ),
                    Text(
                      closedOn == null
                          ? l10n.placementOpenedOn(
                              investment.institution,
                              placementDateLabel(locale, investment.openedOn),
                            )
                          : l10n.placementClosedOn(
                              investment.institution,
                              placementDateLabel(locale, closedOn),
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Flexible(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value == null
                        ? l10n.placementsNoValue
                        : formats.money(value, currency: investment.currency),
                    key: Key('placementDetailsValue-$id'),
                    style: tabularNumberStyle(textTheme.displayMedium!),
                  ),
                ),
              ),
              if (valuedOn != null) ...[
                const SizedBox(width: AppSpacing.smPlus),
                Flexible(
                  flex: 3,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (gain != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formats.money(
                                  gain,
                                  currency: investment.currency,
                                  signed: true,
                                ),
                                key: Key('placementDetailsGain-$id'),
                                style: tabularNumberStyle(
                                  textTheme.bodyMedium!,
                                ),
                              ),
                              if (gainBps != null) ...[
                                const SizedBox(width: AppSpacing.sm),
                                TrendLine(
                                  key: Key('placementDetailsGainShare-$id'),
                                  deltaPct: gainBps / 100,
                                ),
                              ],
                            ],
                          ),
                        Text(
                          l10n.placementValueAt(
                            placementDateLabel(locale, valuedOn),
                          ),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        if (!investment.isClosed) ...[
          PrimaryButton(
            key: const Key('placementEnterValue'),
            label: l10n.placementEnterValue,
            icon: AppIcons.pencil,
            onPressed: () =>
                showValuationModal(context, investment: investment),
          ),
          const SizedBox(width: AppSpacing.sm),
          AppButton(
            key: const Key('placementAddMovement'),
            label: l10n.placementAddMovement,
            icon: AppIcons.plus,
            onPressed: () => showMovementModal(context, investment: investment),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        _PlacementMenu(investment: investment),
      ],
    );
  }
}

/// The left column: legend, chart, then the repères. The chart grows with the
/// room the column has; at its smallest, the column scrolls.
class _Evolution extends StatelessWidget {
  const _Evolution({super.key, required this.investment, required this.detail});

  final Investment investment;
  final AsyncValue<InvestmentDetail> detail;

  static const _padding = EdgeInsets.fromLTRB(
    AppSpacing.pageX,
    0,
    AppSpacing.lg,
    AppSpacing.lg,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final hasRepere =
        investment.paymentCeilingMinor != null ||
        investment.milestoneYears != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - _padding.horizontal;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: _padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: AppSpacing.smPlus,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ChartLegendEntry(
                          color: colors.accent,
                          label: l10n.placementLegendValue,
                        ),
                        ChartLegendEntry(
                          color: colors.textTertiary,
                          label: l10n.placementLegendNetPayments,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxHeight: AppPlacements.chartMaxHeight,
                        ),
                        // The box gives the column its smallest height; the
                        // chart, which cannot be measured, fills the stack.
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const SizedBox(
                              height: AppPlacements.chartMinHeight,
                            ),
                            if (detail case AsyncData(:final value))
                              Positioned.fill(child: _Chart(detail: value)),
                          ],
                        ),
                      ),
                    ),
                    if (!investment.hasValue) ...[
                      const SizedBox(height: AppSpacing.sm),
                      NoteLine(
                        key: const Key('placementNoValueNote'),
                        icon: AppIcons.info,
                        text: l10n.placementNoValueNote,
                      ),
                    ],
                    if (hasRepere) ...[
                      const SectionBreak(gap: AppSpacing.md),
                      _Reperes(
                        investment: investment,
                        sideBySide:
                            width >=
                            MediaQuery.textScalerOf(
                              context,
                            ).scale(AppPlacements.reperesSideBySide),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Chart extends ConsumerWidget {
  const _Chart({required this.detail});

  final InvestmentDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final investment = detail.investment;
    final formats = AppFormats.of(context);
    final points = ref.watch(placementTimelineProvider(investment.id)).value;

    return PlacementChart(
      key: Key('placementChart-${investment.id}'),
      points: points ?? const <TimelinePoint>[],
      semanticLabel: l10n.placementChartLabel(investment.name),
      valueLabel: (minor) =>
          formats.compactMoney(minor, currency: investment.currency),
      readoutFor: (point) => ChartReadout(
        title: placementDateLabel(locale, point.date),
        value:
            '${l10n.placementChartValue(point.valueMinor == null ? l10n.placementsNoValue : formats.money(point.valueMinor!, currency: investment.currency))}\n'
            '${l10n.placementChartNetPayments(formats.money(point.netPaymentsMinor, currency: investment.currency))}',
      ),
    );
  }
}

/// The two repères: the payment ceiling and the age, each only for an
/// envelope that has one (`17-placements.md` §Details). Side by side when
/// the column has the width.
class _Reperes extends StatelessWidget {
  const _Reperes({required this.investment, required this.sideBySide});

  final Investment investment;
  final bool sideBySide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final id = investment.id;
    final ceiling = investment.paymentCeilingMinor;
    final milestone = investment.milestoneYears;
    final milestoneOn = investment.milestoneOn;
    final caption = textTheme.bodySmall?.copyWith(color: colors.textTertiary);
    final formats = AppFormats.of(context);
    final ageCaption = milestoneCaption(l10n, investment.envelope);

    Widget heading(String label, InlineSpan value, Key key) => Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(label, style: context.textStyles.statLabel),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text.rich(
            key: key,
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: tabularNumberStyle(textTheme.bodyMedium!),
          ),
        ),
      ],
    );

    final ceilingBlock = ceiling == null || ceiling <= 0
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(
                l10n.placementCeilingLabel,
                TextSpan(
                  children: [
                    TextSpan(
                      text: formats.money(
                        investment.netPaymentsMinor,
                        currency: investment.currency,
                      ),
                    ),
                    TextSpan(
                      text:
                          ' ${l10n.placementCeilingOf(formats.money(ceiling, currency: investment.currency))}',
                      style: TextStyle(color: colors.textTertiary),
                    ),
                  ],
                ),
                Key('placementCeilingValue-$id'),
              ),
              SizedBox(
                // Its track level with the age's, which carries a labelled mark.
                height:
                    AppSpacing.xsPlus +
                    (sideBySide && milestone != null
                        ? RepereMeter.markReserve
                        : 0),
              ),
              RepereMeter(
                key: Key('placementCeilingMeter-$id'),
                fraction: investment.netPaymentsMinor / ceiling,
                tone: investment.ceilingReached
                    ? RepereTone.over
                    : RepereTone.normal,
              ),
              if (investment.ceilingReached) ...[
                const SizedBox(height: AppSpacing.xsPlus),
                Text(
                  l10n.placementCeilingReached,
                  key: Key('placementCeilingReached-$id'),
                  style: caption,
                ),
              ],
            ],
          );
    final ageBlock = milestone == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(
                l10n.placementAgeLabel,
                TextSpan(text: placementAgeLabel(l10n, investment.ageMonths)),
                Key('placementAgeValue-$id'),
              ),
              const SizedBox(height: AppSpacing.xsPlus),
              RepereMeter(
                key: Key('placementAgeMeter-$id'),
                fraction: investment.ageMonths / _ageScaleMonths,
                tone: investment.milestoneReached
                    ? RepereTone.done
                    : RepereTone.normal,
                markFraction: milestone * 12 / _ageScaleMonths,
                markLabel: milestoneOn == null
                    ? null
                    : l10n.placementMilestoneMark(
                        milestone,
                        placementMonthLabel(locale, milestoneOn),
                      ),
                semanticLabel: placementAgeLabel(l10n, investment.ageMonths),
              ),
            ],
          );
    final both = ceilingBlock != null && ageBlock != null;

    return Column(
      key: Key('placementReperes-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (both && sideBySide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ceilingBlock),
              const SizedBox(width: AppSpacing.xl),
              Expanded(child: ageBlock),
            ],
          )
        else ...[
          ?ceilingBlock,
          if (both) const SizedBox(height: AppSpacing.md),
          ?ageBlock,
        ],
        if (ageBlock != null && ageCaption != null) ...[
          const SizedBox(height: AppSpacing.xsPlus),
          Text(
            ageCaption,
            key: Key('placementMilestoneCaption-$id'),
            style: caption,
          ),
        ],
      ],
    );
  }
}

/// « Mouvements »: payments, withdrawals and declared values in one list,
/// newest first. A row opens its edit modal.
class _Movements extends StatelessWidget {
  const _Movements({super.key, required this.investment, required this.detail});

  final Investment investment;
  final AsyncValue<InvestmentDetail> detail;

  static const _columns = [
    AppTableColumn(label: '', width: AppPlacements.historyDateColumn),
    AppTableColumn(label: ''),
    AppTableColumn(
      label: '',
      width: AppPlacements.historyAmountColumn,
      numeric: true,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final hint = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: colors.textTertiary);
    final linked = investment.linkedMovementCount;

    return Column(
      key: Key('placementMovements-${investment.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.lg,
            right: AppSpacing.pageX,
          ),
          child: SectionHeading(
            title: l10n.placementMovementsTitle,
            trailing: linked == 0
                ? null
                : Text(
                    l10n.placementMovementsLinked(linked),
                    key: const Key('placementMovementsLinked'),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                  ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: edgeTableInset.end,
              bottom: AppSpacing.lg,
            ),
            children: switch (detail) {
              AsyncData(:final value) when value.history.isEmpty => [
                Text(
                  l10n.placementMovementsEmpty,
                  key: const Key('placementMovementsEmpty'),
                  style: hint,
                ),
              ],
              AsyncData(:final value) => [
                for (final entry in value.history)
                  _HistoryRow(
                    entry: entry,
                    investment: investment,
                    columns: _columns,
                  ),
              ],
              AsyncError() => [
                Text(
                  l10n.placementMovementsFailed,
                  key: const Key('placementMovementsFailed'),
                  style: hint,
                ),
              ],
              _ => const [],
            },
          ),
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.entry,
    required this.investment,
    required this.columns,
  });

  final HistoryEntry entry;
  final Investment investment;
  final List<AppTableColumn> columns;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final formats = AppFormats.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final entry = this.entry;
    final figure = tabularNumberStyle(textTheme.bodyMedium!);

    final (label, note, amount, amountColor) = switch (entry) {
      MovementEntry(:final movement) => (
        movement.isWithdrawal
            ? l10n.placementEntryWithdrawal
            : l10n.placementEntryPayment,
        movement.note,
        formats.money(
          movement.amountMinor,
          currency: investment.currency,
          signed: true,
        ),
        colors.text,
      ),
      ValuationEntry(:final valuation) => (
        l10n.placementEntryValuation,
        valuation.note,
        formats.money(valuation.valueMinor, currency: investment.currency),
        colors.textSecondary,
      ),
    };

    return AppTableRow(
      key: Key('placementHistoryRow-${entry.id}'),
      columns: columns,
      onTap: () => switch (entry) {
        MovementEntry(:final movement) => showMovementModal(
          context,
          investment: investment,
          initial: movement,
        ),
        ValuationEntry(:final valuation) => showValuationModal(
          context,
          investment: investment,
          initial: valuation,
        ),
      },
      cells: [
        Text(
          placementDateLabel(locale, entry.date),
          maxLines: 1,
          style: figure.copyWith(color: colors.textSecondary),
        ),
        Text(
          note == null ? label : l10n.placementEntryWithNote(label, note),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(amount, maxLines: 1, style: figure.copyWith(color: amountColor)),
      ],
    );
  }
}

/// The header's `ellipsis` menu: Modifier, Clôturer (Rouvrir once closed),
/// Supprimer.
class _PlacementMenu extends ConsumerStatefulWidget {
  const _PlacementMenu({required this.investment});

  final Investment investment;

  @override
  ConsumerState<_PlacementMenu> createState() => _PlacementMenuState();
}

class _PlacementMenuState extends ConsumerState<_PlacementMenu> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final investment = widget.investment;

    AppMenuItem item(
      String name,
      String label,
      VoidCallback onPressed, {
      bool destructive = false,
    }) => AppMenuItem(
      key: Key('placementMenu-$name'),
      label: label,
      destructive: destructive,
      onPressed: onPressed,
    );

    return AppMenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, AppSpacing.xs),
      menuChildren: [
        item(
          'edit',
          l10n.placementMenuEdit,
          () => showPlacementForm(context, initial: investment),
        ),
        if (investment.isClosed)
          item(
            'reopen',
            l10n.placementMenuReopen,
            () => ref
                .read(placementsControllerProvider.notifier)
                .reopen(investment.id),
          )
        else
          item(
            'close',
            l10n.placementMenuClose,
            () => showClosePlacementModal(context, investment: investment),
          ),
        item(
          'delete',
          l10n.placementMenuDelete,
          () => showDeletePlacementModal(context, ref, investment: investment),
          destructive: true,
        ),
      ],
      child: AppButton(
        key: const Key('placementMenu'),
        label: l10n.placementMenuTooltip,
        icon: AppIcons.ellipsis,
        iconOnly: true,
        onPressed: () => _menu.isOpen ? _menu.close() : _menu.open(),
      ),
    );
  }
}
