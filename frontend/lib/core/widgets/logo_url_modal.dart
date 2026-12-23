import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../pictures/logo_url_controller.dart';
import '../pictures/picture_download.dart';
import '../pictures/pictures.dart';
import '../theme/tokens.dart';
import 'app_modal.dart';
import 'labeled_field.dart';
import 'primary_button.dart';

/// The localized reason a picture didn't become (or stop being) the logo.
String logoFailureText(AppLocalizations l10n, PictureUploadFailure failure) =>
    switch (failure) {
      PictureUploadFailure.tooLarge => l10n.ruleLogoTooLarge(
        maxPictureUploadBytes ~/ (1024 * 1024),
      ),
      PictureUploadFailure.invalidType => l10n.ruleLogoInvalid,
      PictureUploadFailure.generic => l10n.ruleLogoError,
    };

/// The localized reason a picture couldn't be downloaded from an address.
String logoDownloadFailureText(
  AppLocalizations l10n,
  PictureDownloadFailure failure,
) => switch (failure) {
  PictureDownloadFailure.invalidAddress => l10n.ruleLogoUrlInvalidAddress,
  PictureDownloadFailure.unreachable => l10n.ruleLogoUrlUnreachable,
  PictureDownloadFailure.tooLarge => l10n.ruleLogoUrlTooLarge(
    maxPictureUploadBytes ~/ (1024 * 1024),
  ),
  PictureDownloadFailure.notAPicture => l10n.ruleLogoUrlNotAPicture,
};

/// « Logo depuis une adresse » (`08-categories-rules.md` §Other modals,
/// app mockup `m-rules`), 420 px: the lead says what happens, one Geist Mono
/// field for the address. Downloads once the user confirms and closes with
/// the decoded picture, for the crop step; a refused download keeps it open
/// with the reason under the field.
class LogoUrlModal extends ConsumerStatefulWidget {
  const LogoUrlModal({super.key});

  @override
  ConsumerState<LogoUrlModal> createState() => _LogoUrlModalState();
}

class _LogoUrlModalState extends ConsumerState<LogoUrlModal> {
  final _address = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final image = await ref
        .read(logoUrlControllerProvider.notifier)
        .fetch(_address.text);
    if (image != null && mounted) Navigator.of(context).pop(image);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(logoUrlControllerProvider);
    final busy = state.busy;
    final error = switch (state.failure) {
      final failure? => logoDownloadFailureText(l10n, failure),
      null => null,
    };
    return AppModal(
      key: const Key('ruleLogoUrlModal'),
      title: l10n.ruleLogoUrlTitle,
      subtitle: Text(l10n.ruleLogoUrlLead),
      width: AppModalSizes.w420,
      busy: busy,
      // A pasted address is input like any other: the scrim no longer drops
      // it.
      dirty: _address.text.isNotEmpty,
      onSubmit: _fetch,
      actions: [
        const AppModalCancel(key: Key('ruleLogoUrlCancel')),
        PrimaryButton(
          key: const Key('ruleLogoUrlFetch'),
          label: l10n.ruleLogoUrlFetch,
          isLoading: busy,
          onPressed: busy ? null : _fetch,
        ),
      ],
      child: LabeledField(
        label: l10n.ruleLogoUrlLabel,
        errorText: error,
        child: TextField(
          key: const Key('ruleLogoUrlField'),
          controller: _address,
          autofocus: true,
          keyboardType: TextInputType.url,
          style: context.textStyles.mono.copyWith(color: context.colors.text),
          decoration:
              (error == null
                      ? const InputDecoration()
                      : errorFieldDecoration(context))
                  .copyWith(hintText: l10n.ruleLogoUrlHint),
          onChanged: (_) => setState(() {}),
        ),
      ),
    );
  }
}
