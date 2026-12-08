import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/destructive_confirm.dart';
import '../../../l10n/app_localizations.dart';
import '../application/placements_controller.dart';
import '../domain/investment.dart';

/// « Supprimer le placement « … » ? » (`17-placements.md` §Modals): the lead
/// says the values and payments go and the accounts stay. Resolves to `true`
/// once the placement has been deleted. A refusal lands in the panel's
/// banner, so the modal closes either way.
Future<bool> showDeletePlacementModal(
  BuildContext context,
  WidgetRef ref, {
  required Investment investment,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showDestructiveConfirm(
    context,
    title: l10n.placementDeleteTitle(investment.name),
    lead: Text(l10n.placementDeleteLead),
    confirmLabel: l10n.placementDeleteSubmit,
    width: AppSizes.inspector,
    onConfirm: () =>
        ref.read(placementsControllerProvider.notifier).delete(investment.id),
    modalKey: const Key('deletePlacementModal'),
    cancelKey: const Key('deletePlacementCancel'),
    confirmKey: const Key('deletePlacementSubmit'),
  );
}
