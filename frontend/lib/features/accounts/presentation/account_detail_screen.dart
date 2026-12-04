import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/hairline.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/app_localizations.dart';
import '../application/account_detail_controller.dart';
import 'account_detail/chart_block.dart';
import 'account_detail/layout.dart';
import 'account_detail/linked_cards_block.dart';
import 'account_detail/operations_block.dart';
import 'account_detail/settlement_block.dart';
import 'account_detail/summary_line.dart';
import 'account_error_localizer.dart';

/// One account, in depth (`docs/design/16-account-detail.md`): a summary
/// line, the month-end balance chart, the deferred cards on either side of
/// it, and its latest operations. Sections separated by space and a
/// hairline, no card around any of them (`00` §1).
///
/// A view *within* « Comptes »: the sidebar keeps that section selected and
/// the title bar names the account under a « Comptes / » crumb.
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  static const path = '/accounts/:accountId';

  /// The route for [accountId]'s detail.
  static String location(String accountId) => '/accounts/$accountId';

  /// The account id in [path] when it is an account's detail, else `null`.
  static String? idFromPath(String path) {
    final segments = Uri.parse(path).pathSegments;
    return segments.length == 2 && segments.first == 'accounts'
        ? segments[1]
        : null;
  }

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final overview = ref.watch(accountOverviewProvider(accountId));

    return ListView(
      key: const Key('screen-account-detail'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pageX,
        vertical: AppSpacing.pageY,
      ),
      children: switch (overview) {
        AsyncData(:final value) => [
          DetailSummaryLine(overview: value),
          const SectionBreak(),
          DetailChartBlock(overview: value),
          if (value.settlement case final settlement?) ...[
            const SectionBreak(),
            DetailSettlementBlock(card: value.account, settlement: settlement),
          ] else if (value.linkedCards.isNotEmpty) ...[
            const SectionBreak(),
            DetailLinkedCardsBlock(overview: value),
          ],
          const SectionBreak(),
          DetailOperationsBlock(accountId: accountId),
        ],
        AsyncError(:final error) => [
          SizedBox(
            height: 420,
            child: ErrorStateView(
              message: localizeAccountError(l10n, error),
              messageKey: const Key('accountDetailErrorText'),
              retryLabel: l10n.accountsRetry,
              retryKey: const Key('accountDetailRetryButton'),
              onRetry: () => ref.invalidate(accountOverviewProvider(accountId)),
            ),
          ),
        ],
        _ => const [_DetailSkeleton()],
      },
    );
  }
}

// ── Shared bits ─────────────────────────────────────────────────────────────

/// The populated panel's silhouette in `hover` blocks, pulsing as one, so
/// nothing moves when the data lands (`00` §7).
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      key: const Key('accountDetailLoading'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              SkeletonBlock(width: 240, height: 64),
              SizedBox(width: AppSpacing.xxl),
              SkeletonBlock(width: 120, height: 48),
              SizedBox(width: AppSpacing.xxl),
              SkeletonBlock(width: 120, height: 48),
              SizedBox(width: AppSpacing.xxl),
              SkeletonBlock(width: 120, height: 48),
            ],
          ),
          const SectionBreak(),
          const SkeletonBlock(width: 160, height: 16),
          const SizedBox(height: AppSpacing.smPlus),
          const SkeletonBlock(height: detailChartHeight),
          const SectionBreak(),
          const SkeletonBlock(width: 160, height: 16),
          const SizedBox(height: AppSpacing.smPlus),
          for (var i = 0; i < 6; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: SkeletonBlock(height: AppSizes.tableRow / 2),
            ),
        ],
      ),
    );
  }
}
