import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'app_button.dart';
import 'app_modal.dart';

/// The session every modal form runs (`00` §7 « Modal »): what it opened
/// with, whether it now holds unsaved input, one save at a time, and where a
/// refusal is explained.
///
/// - Text inputs made with [textInput] are owned by the session: counted in
///   [dirty] and disposed with the form.
/// - Other choices (a select, a slider, a toggle) count once they are listed
///   in [editedValues]; change them through [edit].
/// - The pristine snapshot is taken after the first frame, so a prefill run
///   in `didChangeDependencies` is what the form opened with. A form whose
///   input arrives later turns [pristineAfterFirstFrame] off and calls
///   [markPristine] itself.
/// - [submit] validates the [formKey]'s form, builds the draft and saves it;
///   [perform] runs any other action under the same guard (a delete). While
///   one runs, [busy] is true and another call is ignored, so a double
///   submit sends one request. A failure goes under the field [perform]'s
///   `fieldOf` names, otherwise to [bannerError].
/// - [confirmDestructive] asks the destructive confirmation of `00` §7.
///
/// [F] is the feature's enum of fields a refusal can point at; `Never` for a
/// form whose refusals always go to the banner.
mixin FormSession<W extends StatefulWidget, F extends Object> on State<W> {
  /// The key of the form's [Form]: [submit] validates it first.
  final formKey = GlobalKey<FormState>();

  final _texts = <TextEditingController>[];
  List<String>? _pristineTexts;
  List<Object?>? _pristineValues;
  bool _dirty = false;
  bool _busy = false;
  String? _bannerError;
  Map<F, String> _fieldErrors = const {};

  /// The form holds input that differs from what it opened with.
  bool get dirty => _dirty;

  /// A save (or another [perform]ed action) is running.
  bool get busy => _busy;

  /// Why the last action failed, when no field explains it.
  String? get bannerError => _bannerError;

  /// Why the last action failed, explained under [field].
  String? fieldError(F field) => _fieldErrors[field];

  /// The form's choices outside its text inputs, compared by `==` with what
  /// they were when the form opened.
  List<Object?> get editedValues => const [];

  /// Whether the pristine snapshot is taken after the first frame. A form
  /// whose input arrives later (loaded from the API) returns `false` and
  /// calls [markPristine] once it has filled its fields.
  bool get pristineAfterFirstFrame => true;

  /// A text input owned by the session.
  TextEditingController textInput([String? text]) {
    final controller = TextEditingController(text: text);
    _texts.add(controller);
    controller.addListener(updateDirty);
    return controller;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && pristineAfterFirstFrame && _pristineTexts == null) {
        markPristine();
      }
    });
  }

  @override
  void dispose() {
    for (final controller in _texts) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Takes the current input as what the form opened with.
  void markPristine() {
    _pristineTexts = [for (final c in _texts) c.text];
    _pristineValues = editedValues;
    updateDirty();
  }

  /// Applies a change to a choice outside the text inputs.
  void edit(VoidCallback change) {
    setState(change);
    updateDirty();
  }

  /// Recomputes [dirty] against the pristine snapshot.
  void updateDirty() {
    if (!mounted) return;
    final texts = _pristineTexts;
    final values = _pristineValues;
    if (texts == null || values == null) return;
    final dirty =
        !listEquals(texts, [for (final c in _texts) c.text]) ||
        !listEquals(values, editedValues);
    if (dirty != _dirty) setState(() => _dirty = dirty);
  }

  /// Validates the form, builds its draft and saves it through [perform].
  /// [draft] returns `null` when the input does not make one.
  Future<void> submit<D, T>({
    required D? Function() draft,
    required Future<T> Function(D draft) save,
    required String Function(Object error) describe,
    F? Function(Object error)? fieldOf,
    void Function(T saved)? onDone,
  }) async {
    if (_busy) return;
    if (!(formKey.currentState?.validate() ?? true)) return;
    final built = draft();
    if (built == null) return;
    await perform<T>(
      () => save(built),
      describe: describe,
      fieldOf: fieldOf,
      onDone: onDone,
    );
  }

  /// Runs [action] once: ignored while another runs, [busy] meanwhile, the
  /// previous errors cleared. On success [onDone] runs (by default the modal
  /// closes with the result); on failure the form stays as typed and the
  /// error, worded by [describe], goes under the field [fieldOf] names or to
  /// the banner. An action whose failure is told elsewhere (a toast) passes
  /// [onError] instead of [describe]: it runs even once the form is gone.
  Future<void> perform<T>(
    Future<T> Function() action, {
    String Function(Object error)? describe,
    F? Function(Object error)? fieldOf,
    void Function(T result)? onDone,
    void Function(Object error)? onError,
  }) async {
    assert(
      (describe == null) != (onError == null),
      'A failure is either described in the form or handled by onError.',
    );
    if (_busy) return;
    setState(() {
      _busy = true;
      _bannerError = null;
      _fieldErrors = const {};
    });
    final T result;
    try {
      result = await action();
    } catch (error) {
      if (onError != null) {
        onError(error);
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (!mounted) return;
      final message = describe!(error);
      final field = fieldOf?.call(error);
      setState(() {
        _busy = false;
        if (field == null) {
          _bannerError = message;
        } else {
          _fieldErrors = {field: message};
        }
      });
      return;
    }
    if (!mounted) return;
    if (onDone != null) {
      setState(() => _busy = false);
      onDone(result);
    } else {
      Navigator.of(context).pop(result);
    }
  }

  /// Shows a message in the banner, outside any [perform] (a local check
  /// that failed).
  void showBannerError(String? message) =>
      setState(() => _bannerError = message);

  /// Puts [message] under [field], outside any [perform] (a local check that
  /// failed); `null` clears it.
  void showFieldError(F field, String? message) => setState(() {
    _fieldErrors = {
      for (final entry in _fieldErrors.entries)
        if (entry.key != field) entry.key: entry.value,
      field: ?message,
    };
  });

  /// The destructive confirmation of `00` §7: [title], the [lead] saying what
  /// goes and what stays, « Annuler » with focus, and a red [confirmLabel].
  /// Resolves to `true` when the user confirmed.
  Future<bool> confirmDestructive({
    required String title,
    required String confirmLabel,
    Widget? lead,
    Key? confirmKey,
    Key? modalKey,
    double width = AppModalSizes.w440,
  }) async {
    final confirmed = await showAppModal<bool>(
      context: context,
      builder: (dialogContext) => AppModal(
        key: modalKey,
        title: title,
        width: width,
        kind: AppModalKind.destructive,
        subtitle: lead,
        actions: [
          const AppModalCancel(),
          AppButton(
            key: confirmKey,
            label: confirmLabel,
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }
}
