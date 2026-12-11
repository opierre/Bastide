import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../accounts/accounts.dart';
import '../../categorization/categorization.dart';
import '../domain/import_batch.dart';
import '../domain/ofx_account_info.dart';
import 'import_targets.dart';
import 'imports_controller.dart';
import 'ofx_account_detection.dart';

/// What one run of imports did, for the toast that confirms it: the summed
/// counts of the batches that wrote, or that every file was rejected.
///
/// A new object per run, compared by identity, so two runs with the same
/// counts still confirm twice.
@immutable
class ImportRunSummary {
  const ImportRunSummary({
    required this.newCount,
    required this.duplicateCount,
    required this.wroteNothing,
  });

  /// Sums [batches], leaving out the `failed` ones: they wrote nothing.
  factory ImportRunSummary.of(List<ImportBatch> batches) {
    final written = batches.where((b) => b.status != ImportStatus.failed);
    return ImportRunSummary(
      newCount: written.fold(0, (sum, b) => sum + b.newCount),
      duplicateCount: written.fold(0, (sum, b) => sum + b.duplicateCount),
      wroteNothing: written.isEmpty,
    );
  }

  final int newCount;
  final int duplicateCount;

  /// Every batch of the run came back `failed`: nothing was written.
  final bool wroteNothing;
}

/// The imports panel's session: the statement lines of the staged file and
/// the imports running on them.
@immutable
class ImportSessionState {
  const ImportSessionState({
    this.lines,
    this.importing = const {},
    this.importingAll = false,
    this.error,
    this.lastSummary,
  });

  /// One verdict per statement of the staged file, or `null` when no file is
  /// staged (see [OfxAccountDetection]).
  final List<OfxAccountMatch>? lines;

  /// The statements being imported right now, by `ACCTID` (`null` for a file
  /// that names no account). Their lines show the spinner and can't be removed.
  final Set<String?> importing;

  /// Whether the run in flight is « Importer tout », whose button then spins.
  final bool importingAll;

  /// What the last failed request threw, for the panel to phrase; `null` once
  /// the user moves on (stages, removes or imports again).
  final Object? error;

  /// What the last run that brought a batch back did; `null` before one.
  final ImportRunSummary? lastSummary;

  bool isImporting(String? statement) => importing.contains(statement);

  ImportSessionState _copyWith({
    List<OfxAccountMatch>? lines,
    bool clearLines = false,
    Set<String?>? importing,
    bool? importingAll,
    Object? error,
    bool clearError = false,
    ImportRunSummary? lastSummary,
  }) => ImportSessionState(
    lines: clearLines ? null : lines ?? this.lines,
    importing: importing ?? this.importing,
    importingAll: importingAll ?? this.importingAll,
    error: clearError ? null : error ?? this.error,
    lastSummary: lastSummary ?? this.lastSummary,
  );
}

/// Opens the account form for a statement no account matches, and returns the
/// account it created (`null` when the user cancels). A presentation callback:
/// the form is a dialog, so only the screen can show it.
typedef CreateDetectedAccount = Future<Account?> Function(OfxAccountInfo info);

/// Stages a file, settles where each of its statements goes and imports them.
///
/// Built on the panel's existing stores — the staged file, the detection
/// verdicts and the user's choices — which it keeps in step, so the screen
/// only renders this state and calls these methods.
///
/// Kept alive with those stores: a run carries on when the user leaves the
/// panel mid-import, and its lines are where they left them on return.
class ImportSessionController extends Notifier<ImportSessionState> {
  @override
  ImportSessionState build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    ref.listen(ofxAccountDetectionProvider, (_, next) {
      state = state._copyWith(lines: next, clearLines: next == null);
    });
    return ImportSessionState(lines: ref.read(ofxAccountDetectionProvider));
  }

  bool _isStaged(PickedImportFile file) =>
      ref.mounted && ref.read(selectedImportFileProvider) == file;

  List<Account> get _accounts =>
      ref.read(accountsControllerProvider).value ?? const <Account>[];

  /// Stages [file] and points each of its statements at the account it names.
  ///
  /// An OFX file carries its own account blocks, so the destinations are read
  /// out of the file rather than asked for. A statement no account matches
  /// describes an account the user hasn't created yet, so [createAccount] is
  /// offered each in turn; when the file can't settle one alone, its line
  /// asks. Stops as soon as another file replaces this one.
  Future<void> stage(
    PickedImportFile file, {
    required CreateDetectedAccount createAccount,
  }) async {
    state = state._copyWith(clearError: true);
    // A choice made for the previous file says nothing about this one.
    ref.read(chosenImportAccountsProvider.notifier).clear();
    ref.read(selectedImportFileProvider.notifier).select(file);

    final List<Account> accounts;
    try {
      accounts = await ref.read(accountsControllerProvider.future);
    } catch (_) {
      // The panel already reports that the account list failed to load;
      // detection just stays silent rather than adding a second error.
      if (ref.mounted) ref.read(ofxAccountDetectionProvider.notifier).clear();
      return;
    }
    if (!_isStaged(file)) return;

    final List<OfxAccountMatch> matches;
    try {
      matches = await ref
          .read(ofxAccountDetectionProvider.notifier)
          .detect(file, accounts);
    } catch (error) {
      // Reported like a failed import rather than dropped: the screen does
      // not await this, so an escaped throw would leave a file with no line.
      if (!_isStaged(file)) return;
      ref.read(ofxAccountDetectionProvider.notifier).clear();
      state = state._copyWith(error: error);
      return;
    }

    // Matched needs nothing — the verdict *is* the destination. The other
    // unresolved cases are put to the user by their line rather than here.
    for (final match in matches) {
      if (!_isStaged(file)) return;
      if (match case OfxAccountUnmatched(:final info)) {
        final created = await createAccount(info);
        if (created != null && _isStaged(file)) resolveTo(info, created);
      }
    }
  }

  /// Records that [account] — just created from [info] — is that statement's
  /// account, so its line stops offering to create it.
  void resolveTo(OfxAccountInfo info, Account account) =>
      ref.read(ofxAccountDetectionProvider.notifier).resolveTo(info, account);

  /// The account a card statement's card is most likely settled from, read
  /// from the staged file; `null` for any other statement.
  Account? settlingAccountOf(OfxAccountInfo info) => info.isCardStatement
      ? settlingAccountFor(info, state.lines ?? const [])
      : null;

  /// Drops the staged file and its lines.
  void clear() {
    ref.read(selectedImportFileProvider.notifier).clear();
    ref.read(ofxAccountDetectionProvider.notifier).clear();
    ref.read(chosenImportAccountsProvider.notifier).clear();
  }

  /// Drops one statement line; the file goes with its last line.
  void remove(String? statement) {
    state = state._copyWith(clearError: true);
    _drop(statement);
  }

  /// Drops [statement]'s line without touching the error: a line leaving
  /// because it imported must not hide that another one of the run failed.
  void _drop(String? statement) {
    ref.read(ofxAccountDetectionProvider.notifier).remove(statement);
    ref.read(chosenImportAccountsProvider.notifier).select(statement, null);
    if (ref.read(ofxAccountDetectionProvider)?.isEmpty ?? true) clear();
  }

  /// Uploads one statement of the staged file into the account it resolved to.
  ///
  /// The line leaves once its batch is back, and the batch tops the history.
  /// A `failed` batch is a normal return: the backend records it in the history
  /// and nothing was written. A request that throws leaves the line staged —
  /// retrying is safe, since a statement already imported into its account
  /// comes back as its original batch.
  Future<void> importOne(OfxAccountMatch match) async {
    final file = ref.read(selectedImportFileProvider);
    final target = importTargetFor(
      match,
      state.lines ?? const [],
      ref.read(chosenImportAccountsProvider),
      _accounts,
    );
    if (target == null || file == null) return;
    await _importTargets(file, [target]);
  }

  /// « Importer tout »: every statement that can import right now, one after
  /// the other. Statements still waiting on an answer keep their line.
  Future<void> importAll() async {
    final file = ref.read(selectedImportFileProvider);
    final targets = readyImportTargets(
      state.lines ?? const [],
      ref.read(chosenImportAccountsProvider),
      _accounts,
    );
    if (targets.isEmpty || file == null) return;
    state = state._copyWith(importingAll: true);
    try {
      await _importTargets(file, targets);
    } finally {
      if (ref.mounted) state = state._copyWith(importingAll: false);
    }
  }

  /// Uploads [targets] in turn and sums them into one [ImportRunSummary].
  ///
  /// Sequential rather than parallel: each import moves balances and history
  /// the next one reads, and the sidecar takes one write at a time anyway.
  /// Every line shows its spinner from the start, so none can be removed or
  /// re-pointed mid-run. A statement that throws keeps its line and the run
  /// moves on: the others don't depend on it, and retrying is safe.
  ///
  /// A file staged mid-run is left alone: a batch of the old file never
  /// removes a line of the new one, even one naming the same statement.
  Future<void> _importTargets(
    PickedImportFile file,
    List<ImportTarget> targets,
  ) async {
    state = state._copyWith(
      importing: {...state.importing, ...targets.map((t) => t.statement)},
      clearError: true,
    );
    final batches = <ImportBatch>[];
    for (final target in targets) {
      try {
        final batch = await ref
            .read(importsControllerProvider.notifier)
            .importFile(
              accountId: target.account.id,
              file: file,
              statement: target.statement,
            );
        if (!ref.mounted) return;
        batches.add(batch);
        ref.read(lastImportResultProvider.notifier).add(batch);
        ref.read(recentImportHighlightsProvider.notifier).mark(batch.id);
        // The run the import started files rows in the background; following
        // it keeps the review badge and queue in step as it does.
        if (batch.categorizationRunId case final runId?) {
          unawaited(ref.read(runControllerProvider.notifier).follow(runId));
        }
        if (_isStaged(file)) _drop(target.statement);
      } catch (error) {
        if (!ref.mounted) return;
        state = state._copyWith(error: error);
      } finally {
        if (ref.mounted) {
          state = state._copyWith(
            importing: {...state.importing}..remove(target.statement),
          );
        }
      }
    }
    if (batches.isNotEmpty) {
      state = state._copyWith(lastSummary: ImportRunSummary.of(batches));
    }
  }
}

final importSessionProvider =
    NotifierProvider<ImportSessionController, ImportSessionState>(
      ImportSessionController.new,
    );
