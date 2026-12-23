import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/inline_banner.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/app_localizations.dart';
import '../application/placements_controller.dart';
import 'placement_form_modal.dart';
import 'placement_details.dart';
import 'placement_labels.dart';
import 'placements_list.dart';
import '../../../core/widgets/app_icon.dart';

/// The Placements panel (`docs/design/17-placements.md`): a flush panel, the
/// placements list on top and the details of the selected one below.
class PlacementsScreen extends ConsumerWidget {
  const PlacementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(placementsControllerProvider);

    const padded = EdgeInsets.symmetric(
      horizontal: AppSpacing.pageX,
      vertical: AppSpacing.pageY,
    );

    return KeyedSubtree(
      key: const Key('screen-placements'),
      child: switch (state) {
        AsyncData(:final value) when value.investments.isEmpty => Padding(
          padding: padded,
          child: EmptyStateView(
            key: const Key('placementsEmptyState'),
            title: l10n.placementsEmptyTitle,
            message: l10n.placementsEmptyMessage,
            action: PrimaryButton(
              key: const Key('placementsEmptyAddButton'),
              label: l10n.placementsAdd,
              icon: AppIcons.plus,
              onPressed: () => showPlacementForm(context),
            ),
          ),
        ),
        AsyncData(:final value) => _Panel(state: value),
        AsyncError() => Padding(
          padding: padded,
          child: ErrorStateView(
            message: l10n.placementsLoadFailed,
            messageKey: const Key('placementsErrorText'),
            retryLabel: l10n.placementsRetry,
            retryKey: const Key('placementsRetryButton'),
            onRetry: () =>
                ref.read(placementsControllerProvider.notifier).refresh(),
          ),
        ),
        _ => const _PlacementsSkeleton(),
      },
    );
  }
}

class _Panel extends ConsumerWidget {
  const _Panel({required this.state});

  final PlacementsState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final selected = state.selectedIn(ref.watch(selectedPlacementProvider));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlacementsSummary(summary: state.summary),
        if (state.actionError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              0,
              AppSpacing.pageX,
              AppPlacements.summaryBottom,
            ),
            child: InlineBanner(
              key: const Key('placementsActionError'),
              message: localizePlacementError(l10n, state.actionError),
              onDismiss: ref
                  .read(placementsControllerProvider.notifier)
                  .clearActionError,
              dismissTooltip: l10n.placementsDismissBanner,
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlacementsList(
                  state: state,
                  selected: selected,
                  maxHeight: _listHeight(context, constraints.maxHeight),
                ),
                const SizedBox(height: AppSpacing.smPlus),
                if (selected != null)
                  Expanded(child: PlacementDetails(investment: selected)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The list's share of [height]: what the details leave it, but never
  /// under its header, 3.5 rows and the banner while the details still show
  /// (`17-placements.md` §Layout).
  double _listHeight(BuildContext context, double height) {
    final header =
        MediaQuery.textScalerOf(context).scale(AppSizes.tableRow / 2) +
        AppSpacing.sm;
    final banner = state.stale.isEmpty
        ? 0.0
        : AppSpacing.smPlus + AppSizes.button + 2 * AppSpacing.sm + 2;
    final smallest =
        header + AppPlacements.listMinRows * AppSizes.tableRow + banner;
    final room = height - AppSpacing.smPlus;
    return math.max(
      room - AppPlacements.detailsHeight,
      math.min(smallest, room - AppPlacements.detailsMinHeight),
    );
  }
}

/// The panel's contribution to the title bar: the primary « Nouveau
/// placement » (`plus`).
class PlacementsTopBarActions extends StatelessWidget {
  const PlacementsTopBarActions({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return PrimaryButton(
      key: const Key('addPlacementButton'),
      label: l10n.placementsAdd,
      icon: AppIcons.plus,
      onPressed: () => showPlacementForm(context),
    );
  }
}

/// Loading: the silhouettes of the list and the details (`00` §7 States of a
/// panel).
class _PlacementsSkeleton extends StatelessWidget {
  const _PlacementsSkeleton();

  static const _gap = SizedBox(height: AppSpacing.sm);

  static Widget _figure(double width, double height) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SkeletonBlock(height: 12, width: 96),
      _gap,
      SkeletonBlock(height: height, width: width),
      _gap,
      const SkeletonBlock(height: 12, width: 110),
    ],
  );

  static List<Widget> _rows(int count) => [
    for (var i = 0; i < count; i++) ...[
      _gap,
      const SkeletonBlock(height: AppSizes.tableRow - AppSpacing.sm),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      key: const Key('placementsLoadingIndicator'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              AppSpacing.pageY,
              AppSpacing.pageX,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _figure(240, 40),
                    const SizedBox(width: AppSpacing.xxl * 2),
                    _figure(130, 20),
                    const SizedBox(width: AppSpacing.xxl),
                    _figure(130, 20),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                const SkeletonBlock(height: 12),
                ..._rows(3),
              ],
            ),
          ),
          Expanded(
            child: PlacementDetailsFrame(
              header: const Row(
                children: [
                  SkeletonBlock(height: 32, width: 32),
                  SizedBox(width: AppSpacing.smPlus),
                  SkeletonBlock(height: 32, width: 150),
                  SizedBox(width: AppSpacing.lg),
                  SkeletonBlock(height: 28, width: 170),
                  Spacer(),
                  SkeletonBlock(height: 28, width: 300),
                ],
              ),
              left: const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageX,
                  0,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBlock(height: 12, width: 200),
                    SizedBox(height: AppSpacing.sm),
                    Flexible(
                      child: SkeletonBlock(
                        height: AppPlacements.chartMaxHeight,
                      ),
                    ),
                    SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(child: SkeletonBlock(height: 36)),
                        SizedBox(width: AppSpacing.xl),
                        Expanded(child: SkeletonBlock(height: 36)),
                      ],
                    ),
                  ],
                ),
              ),
              right: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  left: AppSpacing.lg,
                  right: AppSpacing.pageX,
                ),
                children: [
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SkeletonBlock(height: 12, width: 90),
                  ),
                  ..._rows(8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
