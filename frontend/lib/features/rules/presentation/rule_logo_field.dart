import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/institution_avatar.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/logo_url_modal.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/monogram_avatar.dart';
import '../../../core/widgets/picture_crop_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/rule_logo_controller.dart';
import '../application/rules_controller.dart';

/// The 22 px monogram the rules table and the matched rows show
/// (`docs/design/08` §Rule editor).
const _previewSize = MonogramAvatar.small;

/// The rule editor's « Logo » field: the chip the matched rows will show, and
/// the buttons to give the rule a logo, replace it or remove it.
///
/// A logo hangs off a saved rule, so while a rule is being created the field
/// only says to save it first. Changes apply at once, outside the editor's
/// « Enregistrer »: the upload is its own write, like the avatar's.
class RuleLogoField extends ConsumerWidget {
  const RuleLogoField({super.key, required this.ruleId, required this.name});

  /// The saved rule, or `null` while creating one.
  final String? ruleId;

  /// What the monogram fallback is drawn from: the rule's pattern.
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final ruleId = this.ruleId;
    // Read from the list rather than the rule the editor opened with: an
    // upload changes it while the editor stays open.
    final logo = ruleId == null
        ? null
        : ref.watch(
            rulesControllerProvider.select(
              (rules) => rules.value
                  ?.where((rule) => rule.id == ruleId)
                  .firstOrNull
                  ?.logo,
            ),
          );
    final state = ref.watch(ruleLogoControllerProvider);
    final controller = ref.read(ruleLogoControllerProvider.notifier);

    Future<void> crop(ui.Image image) => showAppModal<void>(
      context: context,
      builder: (_) => _RuleLogoCropModal(ruleId: ruleId!, image: image),
    );

    Future<void> pick() async {
      final image = await controller.pick();
      if (image == null || !context.mounted) return;
      await crop(image);
    }

    Future<void> fromUrl() async {
      final image = await showAppModal<ui.Image>(
        context: context,
        builder: (_) => const LogoUrlModal(),
      );
      if (image == null || !context.mounted) return;
      await crop(image);
    }

    return LabeledField(
      label: l10n.ruleFormLogoLabel,
      helper: ruleId == null
          ? l10n.ruleFormLogoSaveFirst
          : l10n.ruleFormLogoHelper,
      errorText: switch (state.failure) {
        final failure? => logoFailureText(l10n, failure),
        null => null,
      },
      // A new rule shows only the helper: there is no logo to preview yet.
      child: ruleId == null
          ? const SizedBox.shrink()
          : Row(
              children: [
                InstitutionAvatar(
                  key: const Key('ruleFormLogoPreview'),
                  name: name,
                  size: _previewSize,
                  logo: logo,
                  zoomable: true,
                ),
                const SizedBox(width: AppSpacing.smPlus),
                // Wraps rather than overflows: the French labels run long.
                Flexible(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      AppButton(
                        key: const Key('ruleFormLogoChoose'),
                        label: logo == null
                            ? l10n.ruleFormLogoChoose
                            : l10n.ruleFormLogoReplace,
                        onPressed: state.busy ? null : pick,
                      ),
                      AppButton(
                        key: const Key('ruleFormLogoFromUrl'),
                        label: l10n.ruleFormLogoFromUrl,
                        onPressed: state.busy ? null : fromUrl,
                      ),
                      if (logo != null)
                        AppButton(
                          key: const Key('ruleFormLogoRemove'),
                          label: l10n.ruleFormLogoRemove,
                          variant: AppButtonVariant.ghost,
                          onPressed: state.busy
                              ? null
                              : () => controller.remove(ruleId),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// The square crop step between picking a picture and making it the logo.
class _RuleLogoCropModal extends ConsumerWidget {
  const _RuleLogoCropModal({required this.ruleId, required this.image});

  final String ruleId;
  final ui.Image image;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(ruleLogoControllerProvider);
    return PictureCropModal(
      image: image,
      title: l10n.ruleLogoCropTitle,
      lead: l10n.ruleLogoCropLead,
      cancelLabel: l10n.modalCancel,
      saveLabel: l10n.ruleLogoCropSave,
      busy: state.busy,
      failureMessage: switch (state.failure) {
        final failure? => logoFailureText(l10n, failure),
        null => null,
      },
      onSave: (image, crop) => ref
          .read(ruleLogoControllerProvider.notifier)
          .upload(ruleId, image, crop),
    );
  }
}
