import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'app_button.dart';
import 'app_modal.dart';

/// The confirmation of `00` §7: [title] asks the question, [lead] says what
/// goes and what stays, « Annuler » and the [confirmLabel] action. Resolves
/// to `true` once the user confirmed and [onConfirm], if any, succeeded.
///
/// - A destructive one (the default) has a red confirm and focus on
///   « Annuler »; a [reversible] one keeps the ink primary, focused.
/// - [onConfirm] runs inside the modal: busy meanwhile, so a double tap
///   sends one request. When it throws, the modal stays open with the error
///   worded by [describe]; without [describe] the error is rethrown, for an
///   action whose failure is told elsewhere (the panel's banner).
Future<bool> showDestructiveConfirm(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  Widget? lead,
  Future<void> Function()? onConfirm,
  String Function(Object error)? describe,
  bool reversible = false,
  double width = AppModalSizes.w440,
  Key? modalKey,
  Key? cancelKey,
  Key? confirmKey,
}) async {
  final confirmed = await showAppModal<bool>(
    context: context,
    builder: (_) => _ConfirmModal(
      key: modalKey,
      title: title,
      confirmLabel: confirmLabel,
      lead: lead,
      onConfirm: onConfirm,
      describe: describe,
      reversible: reversible,
      width: width,
      cancelKey: cancelKey,
      confirmKey: confirmKey,
    ),
  );
  return confirmed ?? false;
}

class _ConfirmModal extends StatefulWidget {
  const _ConfirmModal({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.lead,
    required this.onConfirm,
    required this.describe,
    required this.reversible,
    required this.width,
    required this.cancelKey,
    required this.confirmKey,
  });

  final String title;
  final String confirmLabel;
  final Widget? lead;
  final Future<void> Function()? onConfirm;
  final String Function(Object error)? describe;
  final bool reversible;
  final double width;
  final Key? cancelKey;
  final Key? confirmKey;

  @override
  State<_ConfirmModal> createState() => _ConfirmModalState();
}

class _ConfirmModalState extends State<_ConfirmModal> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    final action = widget.onConfirm;
    if (action != null) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await action();
      } catch (error) {
        if (!mounted) return;
        setState(() => _busy = false);
        final describe = widget.describe;
        if (describe == null) rethrow;
        setState(() => _error = describe(error));
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AppModal(
      title: widget.title,
      width: widget.width,
      kind: widget.reversible
          ? AppModalKind.confirmation
          : AppModalKind.destructive,
      subtitle: widget.lead,
      busy: _busy,
      saveError: _error,
      actions: [
        AppModalCancel(key: widget.cancelKey),
        AppButton(
          key: widget.confirmKey,
          label: widget.confirmLabel,
          variant: widget.reversible
              ? AppButtonVariant.primary
              : AppButtonVariant.destructive,
          isLoading: _busy,
          onPressed: _busy ? null : _confirm,
        ),
      ],
    );
  }
}
