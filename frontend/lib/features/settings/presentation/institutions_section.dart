import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/institutions/institution.dart';
import '../../../core/institutions/institutions_provider.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/institution_avatar.dart';
import '../../../core/widgets/monogram_avatar.dart';
import '../../../core/widgets/note_line.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/app_localizations.dart';
import 'institution_edit_modal.dart';
import 'setting_row.dart';

/// Établissements: every bank and investment company the user's accounts,
/// placements and loans name, each once, to rename it or give it a logo
/// (`09-settings.md` §Établissements).
class InstitutionsSection extends ConsumerWidget {
  const InstitutionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return switch (ref.watch(institutionsProvider)) {
      AsyncValue(:final value?) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroupTitle(
            title: l10n.settingsSectionInstitutions,
            first: true,
          ),
          if (value.isEmpty)
            _Row(
              title: l10n.institutionsEmptyTitle,
              caption: l10n.institutionsEmptyBody,
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: NoteLine(text: l10n.institutionsNote, icon: AppIcons.lock),
            ),
            for (final institution in value)
              _InstitutionRow(
                key: Key('institutionRow-${institution.name}'),
                institution: institution,
              ),
          ],
        ],
      ),
      AsyncValue(hasError: true) => ErrorStateView(
        message: l10n.institutionsLoadError,
        retryLabel: l10n.settingsAiRetry,
        onRetry: () => ref.invalidate(institutionsProvider),
      ),
      _ => const SettingsSkeleton(),
    };
  }
}

/// « 1 compte », « 1 placement », « 1 crédit »: the kinds an institution has.
List<String> institutionUsage(
  AppLocalizations l10n,
  Institution institution,
) => [
  if (institution.accountCount > 0)
    l10n.accountsCount(institution.accountCount),
  if (institution.placementCount > 0)
    l10n.institutionPlacements(institution.placementCount),
  if (institution.loanCount > 0) l10n.institutionLoans(institution.loanCount),
];

class _InstitutionRow extends StatelessWidget {
  const _InstitutionRow({super.key, required this.institution});

  final Institution institution;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    void edit() => showAppModal<void>(
      context: context,
      builder: (_) => InstitutionEditModal(institution: institution),
    );
    return _Row(
      leading: InstitutionAvatar(
        name: institution.name,
        logo: institution.logo,
        size: MonogramAvatar.large,
      ),
      title: institution.name,
      caption: institutionUsage(l10n, institution).join(' · '),
      // The visible label repeats on every row; the accessible one says whose.
      action: Semantics(
        container: true,
        button: true,
        label: l10n.institutionEditNamed(institution.name),
        onTap: edit,
        excludeSemantics: true,
        child: AppButton(
          key: Key('institutionEdit-${institution.name}'),
          label: l10n.institutionEdit,
          onPressed: edit,
        ),
      ),
    );
  }
}

/// A setting row whose name takes the width left by its avatar and button.
class _Row extends StatelessWidget {
  const _Row({
    this.leading,
    required this.title,
    required this.caption,
    this.action,
  });

  final Widget? leading;
  final String title;
  final String caption;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: SettingRowMetrics.paddingY),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Row(
        children: [
          if (leading case final leading?) ...[
            leading,
            const SizedBox(width: AppSpacing.smPlus),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.labelLarge?.copyWith(color: colors.text),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  caption,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          if (action case final action?) ...[
            const SizedBox(width: AppSpacing.smPlus),
            action,
          ],
        ],
      ),
    );
  }
}
