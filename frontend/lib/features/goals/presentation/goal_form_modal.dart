import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/form_session.dart';
import '../../../core/widgets/labeled_field.dart';
import '../../../core/widgets/modal_parts.dart';
import '../../../core/widgets/money_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/current_user_provider.dart';
import '../application/goal_image_controller.dart';
import '../application/goal_inputs.dart';
import '../application/goals_controller.dart';
import '../data/goals_repository.dart';
import '../domain/goal.dart';
import 'goal_image_crop_modal.dart';
import 'goal_labels.dart';

/// Opens the create/edit goal modal. Resolves to the saved goal, or `null` when
/// the user cancelled.
Future<Goal?> showGoalForm(BuildContext context, {Goal? initial}) {
  return showAppModal<Goal>(
    context: context,
    builder: (_) => GoalFormModal(initial: initial),
  );
}

/// The 440 px « Nouvel objectif » modal, reused for editing
/// (`11-goals.md` §Modals, proposal v6 `m-goals`): Nom, then Montant cible
/// and Échéance (facultative, a month) side by side, then Image
/// (facultative).
///
/// Deliberately short: nothing here asks about an account, because a goal
/// has none. The image is picked and cropped here but uploaded once the goal
/// is saved.
///
/// The footer has no « Supprimer »: deleting a goal is the inspector's
/// trash tool button, next to edit and archive.
class GoalFormModal extends ConsumerStatefulWidget {
  const GoalFormModal({super.key, this.initial});

  final Goal? initial;

  @override
  ConsumerState<GoalFormModal> createState() => _GoalFormModalState();
}

class _GoalFormModalState extends ConsumerState<GoalFormModal>
    with FormSession<GoalFormModal, Never> {
  late final _nameController = textInput(widget.initial?.name);
  late final _targetController = textInput();
  late final _dateController = textInput(switch (widget.initial?.targetDate) {
    final date? => formatMonthInput(date),
    null => null,
  });

  /// Guards the one-time locale-aware fill of the amount field. Done in
  /// [didChangeDependencies] because it must round-trip through the same
  /// formatter that re-parses it on submit, and that needs the active locale
  /// — unavailable before the widget is mounted.
  bool _filled = false;

  /// The banner the user cropped in this form, not yet uploaded.
  Uint8List? _image;

  /// Whether the user dropped the goal's existing banner.
  bool _removeImage = false;

  /// Why the last picked file was refused, under the image field.
  String? _imageError;

  bool get _isEditing => widget.initial != null;

  @override
  List<Object?> get editedValues => [_image, _removeImage];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final goal = widget.initial;
    if (goal == null) return;
    final locale = Localizations.localeOf(context).toString();
    _targetController.text = formatMoneyInput(goal.targetMinor, locale);
  }

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final controller = ref.read(goalsControllerProvider.notifier);
    return submit<GoalDraft, Goal>(
      draft: () => goalDraftFromInputs(
        name: _nameController.text,
        target: _targetController.text,
        deadline: _dateController.text,
        locale: locale,
      ),
      save: (draft) => _isEditing
          ? controller.updateGoal(
              widget.initial!.id,
              name: draft.name,
              targetMinor: draft.targetMinor,
              targetDate: draft.targetDate,
              image: _image,
              removeImage: _removeImage,
            )
          : controller.create(
              name: draft.name,
              targetMinor: draft.targetMinor,
              targetDate: draft.targetDate,
              image: _image,
            ),
      describe: (error) => localizeGoalError(l10n, error),
    );
  }

  Future<void> _pickImage() async {
    final png = await pickGoalImageBytes(context, ref);
    if (!mounted) return;
    final failure = ref.read(goalImageControllerProvider).failure;
    edit(() {
      if (png != null) {
        _image = png;
        _removeImage = false;
        _imageError = null;
      } else if (failure != null) {
        _imageError = goalImageFailureText(
          AppLocalizations.of(context)!,
          failure,
        );
      }
    });
  }

  void _dropImage() => edit(() {
    _image = null;
    _removeImage = widget.initial?.hasImage ?? false;
    _imageError = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    // The goal's own currency when it has one, else the profile's. The app is
    // one currency per user, so the two only ever differ while the profile is
    // still loading.
    final currency =
        widget.initial?.currency ??
        ref.watch(currentUserProvider)?.currency ??
        '';
    const gap = SizedBox(height: AppSpacing.fieldGap);

    return AppModal(
      key: const Key('goalFormModal'),
      title: _isEditing ? l10n.goalFormEditTitle : l10n.goalFormCreateTitle,
      width: AppModalSizes.w440,
      dirty: dirty,
      busy: busy,
      saveError: bannerError,
      onSubmit: _submit,
      actions: [
        const AppModalCancel(key: Key('goalFormCancel')),
        PrimaryButton(
          key: const Key('goalFormSubmit'),
          label: l10n.goalFormSave,
          isLoading: busy,
          onPressed: busy ? null : _submit,
        ),
      ],
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: l10n.goalFormNameLabel,
              child: TextFormField(
                key: const Key('goalFormName'),
                controller: _nameController,
                autofocus: true,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? l10n.goalFormNameRequired
                    : null,
              ),
            ),
            gap,
            ModalFieldRow(
              start: ModalFieldCell(
                label: l10n.goalFormTargetLabel,
                input: MoneyField(
                  key: const Key('goalFormTarget'),
                  controller: _targetController,
                  currency: currency,
                  validator: (value) =>
                      parseGoalTarget(value ?? '', locale) == null
                      ? l10n.goalFormTargetInvalid
                      : null,
                ),
              ),
              end: ModalFieldCell(
                label: l10n.goalFormDateLabel,
                input: MonthField(
                  key: const Key('goalFormDate'),
                  controller: _dateController,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100, 12, 31),
                  hintText: l10n.goalFormDateHint,
                  calendarTooltip: l10n.goalFormDatePick,
                  validator: (value) => goalDeadlineIsValid(value ?? '')
                      ? null
                      : l10n.goalFormDateInvalid,
                ),
              ),
            ),
            gap,
            LabeledField(
              label: l10n.goalFormImageLabel,
              errorText: _imageError,
              child: _ImageField(
                image: _image,
                existing: _removeImage ? null : widget.initial?.imageRef,
                onPick: busy ? null : _pickImage,
                onRemove: busy ? null : _dropImage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The optional banner: a 36 × 24 thumbnail of the chosen (or current)
/// picture, then « Choisir une image » and, when there is one, « Retirer ».
class _ImageField extends ConsumerWidget {
  const _ImageField({
    required this.image,
    required this.existing,
    required this.onPick,
    required this.onRemove,
  });

  /// Cropped in this form, not yet uploaded.
  final Uint8List? image;

  /// The goal's current banner, unless the user dropped it.
  final GoalImageRef? existing;

  final VoidCallback? onPick;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final existing = this.existing;
    final shown =
        image ??
        (existing == null
            ? null
            : ref.watch(goalImageProvider(existing)).value);
    final hasImage = image != null || existing != null;

    return Row(
      children: [
        if (shown != null) ...[
          ClipRRect(
            key: const Key('goalFormImagePreview'),
            borderRadius: BorderRadius.circular(AppRadii.item),
            child: Image.memory(
              shown,
              width: AppGoalBanner.thumbWidth,
              height: AppGoalBanner.thumbHeight,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        AppButton(
          key: const Key('goalFormImagePick'),
          label: l10n.goalFormImagePick,
          icon: LucideIcons300.image,
          onPressed: onPick,
        ),
        if (hasImage) ...[
          const SizedBox(width: AppSpacing.sm),
          AppButton(
            key: const Key('goalFormImageRemove'),
            label: l10n.goalFormImageRemove,
            variant: AppButtonVariant.ghost,
            onPressed: onRemove,
          ),
        ],
      ],
    );
  }
}
