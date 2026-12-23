import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/imports_repository.dart';
import '../domain/import_batch.dart';

/// Extensions the file picker and the drop target both accept.
const importFileExtensions = ['ofx', 'qfx'];

/// A file the user has chosen but not yet imported, held in memory.
///
/// Bytes rather than a path: the sidecar takes the file as a multipart upload,
/// and a statement is small enough that reading it once up front is simpler
/// than keeping a handle open until the user commits it.
@immutable
class PickedImportFile {
  const PickedImportFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;

  /// Lowercased extension, or `''` when the name carries none.
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot == -1 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

/// Opens the native file dialog. Behind an interface so widget tests can drive
/// the panel without a platform channel — see the testing skill.
class ImportFilePicker {
  const ImportFilePicker();

  Future<PickedImportFile?> pick() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'OFX / QFX', extensions: importFileExtensions),
      ],
    );
    if (file == null) return null;
    return PickedImportFile(name: file.name, bytes: await file.readAsBytes());
  }
}

final importFilePickerProvider = Provider<ImportFilePicker>(
  (ref) => const ImportFilePicker(),
);

/// Import history, most recent first, and the import action itself.
///
/// An import prepends its batch at once, the response being the new history
/// entry. The history then reloads, as it does on an account edit: either can
/// open or settle the balance mismatch of any earlier statement. Failures
/// propagate to the caller rather than replacing `state` — a rejected file
/// shouldn't blank out the history behind it.
class ImportsController extends AsyncNotifier<List<ImportBatch>> {
  @override
  Future<List<ImportBatch>> build() {
    ref.reloadOn(const {DataChange.ledger, DataChange.balances});
    return ref.read(importsRepositoryProvider).listBatches();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(importsRepositoryProvider).listBatches(),
    );
  }

  /// Imports [file] into [accountId] — only its [statement] (the `ACCTID`)
  /// when the file covers several accounts.
  ///
  /// Returns the batch so the panel can show its result. A `failed` batch is a
  /// normal return, not a throw: the backend records the rejected file in the
  /// history with its error message, and the panel reports it calmly.
  Future<ImportBatch> importFile({
    required String accountId,
    required PickedImportFile file,
    String? statement,
  }) async {
    final batch = await ref
        .read(importsRepositoryProvider)
        .importFile(
          accountId: accountId,
          fileName: file.name,
          bytes: file.bytes,
          statement: statement,
        );

    final failed = batch.status == ImportStatus.failed;

    // Re-importing an identical file returns the original batch rather than a
    // new one, so replace a matching entry instead of listing it twice.
    // A history that failed or is still loading is re-read instead: the batch
    // alone would pass for the whole history. The change reported below does it,
    // except after a `failed` batch, which reports none.
    if (state case AsyncData(:final value)) {
      state = AsyncValue.data([
        batch,
        ...value.where((existing) => existing.id != batch.id),
      ]);
    } else if (failed) {
      unawaited(refresh());
    }

    // An import writes rows and moves the account's balance, so every panel reading
    // either is stale the moment it lands. A `failed` batch wrote nothing, so it
    // leaves them alone.
    if (!failed) {
      ref.reportChange(DataChange.ledger);
    }
    return batch;
  }
}

final importsControllerProvider =
    AsyncNotifierProvider<ImportsController, List<ImportBatch>>(
      ImportsController.new,
    );

/// The accounts the user picked to settle statements that couldn't name their
/// own destination — an ambiguous match, or a file with no readable account
/// block — keyed by the statement's `ACCTID` (`null` for that unreadable file).
///
/// Not a destination selector: it is empty on every well-formed statement, and
/// is only ever consulted when [ofxAccountDetectionProvider] came back without
/// an answer. Cleared whenever the staged file changes, so a choice made for
/// one file can never carry over to the next.
class ChosenImportAccounts extends Notifier<Map<String?, String>> {
  @override
  Map<String?, String> build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    return const {};
  }

  void select(String? statement, String? accountId) => state = {
    for (final entry in state.entries)
      if (entry.key != statement) entry.key: entry.value,
    statement: ?accountId,
  };

  void clear() => state = const {};
}

final chosenImportAccountsProvider =
    NotifierProvider<ChosenImportAccounts, Map<String?, String>>(
      ChosenImportAccounts.new,
    );

/// The file staged in the drop zone, before it is imported.
class SelectedImportFile extends Notifier<PickedImportFile?> {
  @override
  PickedImportFile? build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    return null;
  }

  void select(PickedImportFile? file) => state = file;

  void clear() => state = null;
}

final selectedImportFileProvider =
    NotifierProvider<SelectedImportFile, PickedImportFile?>(
      SelectedImportFile.new,
    );

/// The batches imported in this session, newest first.
///
/// Separate from the history list because it answers a different question —
/// "did the user just import something" — which is what the card-settlement
/// warnings wait for: they qualify an import's result and stay hidden until
/// one has run.
class LastImportResult extends Notifier<List<ImportBatch>?> {
  @override
  List<ImportBatch>? build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    return null;
  }

  void set(List<ImportBatch>? batches) => state = batches;

  void add(ImportBatch batch) => state = [batch, ...?state];
}

final lastImportResultProvider =
    NotifierProvider<LastImportResult, List<ImportBatch>?>(
      LastImportResult.new,
    );

/// How long a freshly imported batch stays highlighted at the top of the
/// history (`docs/design/06-imports.md`), its fade included.
const importHighlightDuration = Duration(seconds: 4);

/// The batches just imported whose history row has not arrived yet, so the
/// user sees where the file they imported went.
///
/// The history row takes an id when it is drawn and plays its own arrival
/// from there (`RowArrival`): the highlight's timing lives in the row, not
/// in a timer here, and leaving the panel mid-highlight does not replay it.
class RecentImportHighlights extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void mark(String batchId) => state = {...state, batchId};

  /// The rows of [batchIds] have arrived.
  void consume(Iterable<String> batchIds) {
    final taken = batchIds.toSet();
    if (!state.any(taken.contains)) return;
    state = {...state.where((id) => !taken.contains(id))};
  }
}

final recentImportHighlightsProvider =
    NotifierProvider<RecentImportHighlights, Set<String>>(
      RecentImportHighlights.new,
    );
