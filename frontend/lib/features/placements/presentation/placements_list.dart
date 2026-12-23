import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/formats.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/inline_banner.dart';
import '../../../core/widgets/institution_avatar.dart';
import '../../../core/widgets/note_line.dart';
import '../../../core/widgets/status_text.dart';
import '../../../core/widgets/summary_line.dart';
import '../../../core/widgets/trend_line.dart';
import '../../../l10n/app_localizations.dart';
import '../application/placements_controller.dart';
import '../domain/investment.dart';
import 'placement_labels.dart';
import 'valuation_modal.dart';
import '../../../core/widgets/app_icon.dart';

/// The top of the Placements panel (`17-placements.md` §List): the summary
/// line with the note beside it. The table and the stale-value banner follow
/// in [PlacementsList].
class PlacementsSummary extends StatelessWidget {
  const PlacementsSummary({super.key, required this.summary});

  final InvestmentSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageX,
        AppSpacing.pageY,
        AppSpacing.pageX,
        AppPlacements.summaryBottom,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            // The figures keep their own width; only amounts too large for
            // the window scale down, so none is ever cut.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    constraints.maxWidth -
                    AppSpacing.xl -
                    AppPlacements.noteMinWidth,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: _SummaryLine(summary: summary),
              ),
            ),
            const SizedBox(width: AppSpacing.xl),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppPlacements.noteMaxWidth,
                  ),
                  child: NoteLine(
                    key: const Key('placementsNote'),
                    icon: AppIcons.lock,
                    text: l10n.placementsNote,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The table and, under it, the stale-value banner (`17-placements.md`
/// §List). As tall as its rows, or as [maxHeight] allows: the rows scroll
/// then, between the header and the banner.
class PlacementsList extends ConsumerStatefulWidget {
  const PlacementsList({
    super.key,
    required this.state,
    required this.selected,
    required this.maxHeight,
  });

  final PlacementsState state;

  /// The placement the details show.
  final Investment? selected;

  final double maxHeight;

  @override
  ConsumerState<PlacementsList> createState() => _PlacementsListState();
}

class _PlacementsListState extends ConsumerState<PlacementsList> {
  final _selectedRow = GlobalKey();

  @override
  void didUpdateWidget(PlacementsList old) {
    super.didUpdateWidget(old);
    // A placement just created may sit past the visible rows.
    if (old.selected?.id == widget.selected?.id) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _selectedRow.currentContext;
      if (row == null) return;
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(row, alignmentPolicy: policy);
      }
    });
  }

  static List<AppTableColumn> _columns(AppLocalizations l10n) => [
    AppTableColumn(label: l10n.placementsColumnPlacement, flex: 3),
    AppTableColumn(label: l10n.placementsColumnInstitution, flex: 2),
    AppTableColumn(
      label: l10n.placementsColumnEnvelope,
      width: AppPlacements.envelopeColumn,
    ),
    AppTableColumn(
      label: l10n.placementsColumnOpened,
      width: AppPlacements.openedColumn,
    ),
    AppTableColumn(
      label: l10n.placementsColumnNetPayments,
      width: AppPlacements.netPaymentsColumn,
      numeric: true,
    ),
    AppTableColumn(
      label: l10n.placementsColumnValue,
      width: AppPlacements.valueColumn,
      numeric: true,
    ),
    AppTableColumn(
      label: l10n.placementsColumnGain,
      width: AppPlacements.gainColumn,
      numeric: true,
    ),
    AppTableColumn(
      label: l10n.placementsColumnValuedOn,
      width: AppPlacements.valuedOnColumn,
      numeric: true,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final columns = _columns(AppLocalizations.of(context)!);
    final select = ref.read(selectedPlacementProvider.notifier).select;
    final selectedId = widget.selected?.id;
    final stale = widget.state.stale;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTableHeader(columns: columns, inset: edgeTableInset),
          Flexible(
            child: SingleChildScrollView(
              key: const Key('placementsList'),
              child: Column(
                children: [
                  for (final investment in widget.state.investments)
                    KeyedSubtree(
                      key: investment.id == selectedId ? _selectedRow : null,
                      child: _PlacementRow(
                        investment: investment,
                        columns: columns,
                        selected: investment.id == selectedId,
                        onTap: () => select(investment.id),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (stale.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageX,
                AppSpacing.smPlus,
                AppSpacing.pageX,
                0,
              ),
              child: _StaleBanner(stale: stale),
            ),
        ],
      ),
    );
  }
}

/// One banner whatever the number of stale values: the first one, with its
/// action, then « et {n} autres ».
class _StaleBanner extends StatelessWidget {
  const _StaleBanner({required this.stale});

  final List<Investment> stale;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodyMedium;
    final first = stale.first;

    return InlineBanner.custom(
      key: Key('placementStaleBanner-${first.id}'),
      tone: BannerTone.warning,
      icon: AppIcons.clockAlert,
      actions: [
        AppButton(
          key: Key('placementStaleAction-${first.id}'),
          label: l10n.placementsStaleAction,
          onPressed: () => showValuationModal(context, investment: first),
        ),
      ],
      content: Row(
        children: [
          Flexible(
            child: Text(l10n.placementsStaleBanner(first.name), style: style),
          ),
          if (stale.length > 1) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              l10n.placementsStaleMore(stale.length - 1),
              key: const Key('placementsStaleMore'),
              style: style?.copyWith(color: context.colors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// « Valeur déclarée » at 40 px, then « Versements nets » and « Plus-value
/// latente » at 20 px behind a vertical hairline (`00` §7 Summary line).
/// Every figure is neutral, the gain with its sign; its trend line is
/// coloured like the dashboard's (`00` §2.3).
class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.summary});

  final InvestmentSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final formats = AppFormats.of(context);
    final lastValued = summary.lastValuedOn;
    final gainBps = summary.gainBps;
    final hasValue = summary.valuedCount > 0;

    Widget item({
      required Key key,
      required String label,
      required String figure,
      required TextStyle style,
      String? caption,
      Key? captionKey,
      Widget? below,
    }) => SummaryItem(
      label: label,
      labelGap: AppSpacing.xs,
      caption: caption,
      captionKey: captionKey,
      below: below,
      figure: Text(
        figure,
        key: key,
        maxLines: 1,
        style: tabularNumberStyle(style),
      ),
    );

    return IntrinsicHeight(
      key: const Key('placementsSummary'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          item(
            key: const Key('placementsSummaryValue'),
            label: l10n.placementsSummaryValue,
            figure: formats.money(
              summary.declaredValueMinor,
              currency: summary.currency,
            ),
            style: textTheme.displayLarge!,
            caption: lastValued == null
                ? l10n.placementsSummaryCount(summary.openCount)
                : l10n.placementsSummaryCaption(
                    summary.openCount,
                    placementDateLabel(locale, lastValued),
                  ),
            captionKey: const Key('placementsSummaryCaption'),
          ),
          const SummaryHairline(),
          item(
            key: const Key('placementsSummaryNetPayments'),
            label: l10n.placementsSummaryNetPayments,
            figure: formats.money(
              summary.netPaymentsMinor,
              currency: summary.currency,
            ),
            style: textTheme.displaySmall!,
            caption: l10n.placementsSummaryNetPaymentsCaption,
          ),
          const SizedBox(width: AppSpacing.xxl),
          item(
            key: const Key('placementsSummaryGain'),
            label: l10n.placementsSummaryGain,
            figure: hasValue
                ? formats.money(
                    summary.unrealisedGainMinor,
                    currency: summary.currency,
                    signed: true,
                  )
                : l10n.placementsNoValue,
            style: textTheme.displaySmall!,
            below: !hasValue || gainBps == null
                ? null
                : TrendLine(
                    key: const Key('placementsSummaryGainShare'),
                    deltaPct: gainBps / 100,
                    caption: l10n.placementsSummaryGainShare,
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlacementRow extends StatelessWidget {
  const _PlacementRow({
    required this.investment,
    required this.columns,
    required this.selected,
    required this.onTap,
  });

  final Investment investment;
  final List<AppTableColumn> columns;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    final dimmed = investment.isClosed;
    final id = investment.id;
    final figure = tabularNumberStyle(
      textTheme.bodyMedium!,
    ).copyWith(color: dimmed ? colors.textTertiary : colors.text);
    final detail = textTheme.bodyMedium?.copyWith(
      color: dimmed ? colors.textTertiary : colors.textSecondary,
    );
    final formats = AppFormats.of(context);
    final value = investment.lastValueMinor;
    final gain = investment.unrealisedGainMinor;
    final gainBps = investment.gainBps;
    final valuedOn = investment.lastValuedOn;

    return AppTableRow(
      key: Key('placementRow-$id'),
      columns: columns,
      inset: edgeTableInset,
      selected: selected,
      dimmed: dimmed,
      onTap: onTap,
      cells: [
        Row(
          children: [
            InstitutionAvatar.institution(name: investment.institution),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                investment.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(
                  color: dimmed ? colors.textTertiary : colors.text,
                ),
              ),
            ),
          ],
        ),
        Text(investment.institution, style: detail),
        Text(envelopeLabel(l10n, investment.envelope), style: detail),
        Text(
          placementOpenedLabel(locale, investment.openedOn),
          key: Key('placementOpened-$id'),
          style: detail,
        ),
        Text(
          formats.money(
            investment.netPaymentsMinor,
            currency: investment.currency,
          ),
          key: Key('placementNetPayments-$id'),
          maxLines: 1,
          style: figure,
        ),
        Text(
          value == null
              ? l10n.placementsNoValue
              : formats.money(value, currency: investment.currency),
          key: Key('placementValue-$id'),
          maxLines: 1,
          style: figure.copyWith(fontWeight: FontWeight.w500),
        ),
        // The amount stays neutral, its trend alone is coloured (`00` §2.3);
        // a very large one scales down rather than lose a digit.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                gain == null
                    ? l10n.placementsNoValue
                    : formats.money(
                        gain,
                        currency: investment.currency,
                        signed: true,
                      ),
                key: Key('placementGain-$id'),
                style: figure,
              ),
              if (gain != null && gainBps != null) ...[
                const SizedBox(width: AppSpacing.sm),
                TrendLine(
                  key: Key('placementGainShare-$id'),
                  deltaPct: gainBps / 100,
                ),
              ],
            ],
          ),
        ),
        if (valuedOn != null && investment.valueStale && !dimmed)
          StatusText(
            key: Key('placementValuedOn-$id'),
            tone: StatusTone.warning,
            icon: AppIcons.clockAlert,
            label: placementDateLabel(locale, valuedOn),
          )
        else
          Text(
            valuedOn == null
                ? l10n.placementsNoValue
                : placementDateLabel(locale, valuedOn),
            key: Key('placementValuedOn-$id'),
            maxLines: 1,
            style: tabularNumberStyle(textTheme.bodyMedium!).copyWith(
              color: dimmed ? colors.textTertiary : colors.textSecondary,
            ),
          ),
      ],
    );
  }
}
