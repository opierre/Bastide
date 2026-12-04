import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/dashed_border.dart';
import '../../../core/widgets/inline_banner.dart';
import '../../../core/widgets/monogram_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/status_text.dart';
import '../../../l10n/app_localizations.dart';
import '../../accounts/application/accounts_controller.dart';
import '../../accounts/domain/account.dart';
import '../../accounts/presentation/account_form.dart';
import '../../accounts/presentation/account_type_label.dart';
import '../../accounts/presentation/card_settlement_warnings.dart';
import '../application/import_session.dart';
import '../application/import_targets.dart';
import '../application/imports_controller.dart';
import '../application/ofx_account_detection.dart';
import '../domain/ofx_account_info.dart';
import '../../../core/widgets/app_tooltip.dart';
import 'import_error_localizer.dart';
import 'import_history.dart';

/// The imports panel (`docs/design/06-imports.md`): a compact drop target,
/// one line per statement of the selected file, then the history.
///
/// There is no destination field. An OFX file carries its own account block,
/// so the panel reads the destination out of the file and only asks when the
/// file leaves the question genuinely open — see [OfxAccountMatch].
///
/// The account list comes from the accounts feature's controller provider — its
/// published surface, not its internals — because "which account does this
/// statement belong to" is the one question this panel cannot answer alone.
class ImportsScreen extends ConsumerStatefulWidget {
  const ImportsScreen({super.key});

  static const path = '/imports';

  @override
  ConsumerState<ImportsScreen> createState() => _ImportsScreenState();
}

class _ImportsScreenState extends ConsumerState<ImportsScreen> {
  ImportSessionController get _session =>
      ref.read(importSessionProvider.notifier);

  Future<void> _pickFile() async {
    final picked = await ref.read(importFilePickerProvider).pick();
    if (picked != null) _stage(picked);
  }

  void _stage(PickedImportFile file) =>
      _session.stage(file, createAccount: _openAccountForm);

  /// Opens the account form pre-filled from the statement and hands back the
  /// account it creates; `null` when the user cancels or the panel is gone.
  Future<Account?> _openAccountForm(OfxAccountInfo info) async {
    if (!mounted) return null;
    final l10n = AppLocalizations.of(context)!;
    final created = await showAccountForm(
      context,
      // Its rule is offered with the import's result, once the card's history
      // is in: that is what the rule's start date is read from.
      offerSettlementRule: false,
      prefill: _prefillFrom(
        info,
        l10n,
        settlementAccountId: _session.settlingAccountOf(info)?.id,
      ),
    );
    return mounted ? created : null;
  }

  /// A line's « Créer le compte »: the statement imports into the account the
  /// form creates. Cancelling leaves the line and its button in place, so the
  /// offer can be taken up later.
  Future<void> _createDetectedAccount(OfxAccountInfo info) async {
    final created = await _openAccountForm(info);
    if (created != null) _session.resolveTo(info, created);
  }

  /// The toast that confirms what a run did: its summed counts, or that the
  /// files the backend rejected changed nothing.
  void _confirm(ImportRunSummary summary) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    final l10n = AppLocalizations.of(context)!;
    if (summary.wroteNothing) {
      showAppToastOn(
        overlay,
        title: l10n.importFailedNote,
        tone: BannerTone.error,
      );
      return;
    }
    showAppToastOn(
      overlay,
      title: l10n.importToastSummary(summary.newCount, summary.duplicateCount),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accounts = ref.watch(accountsControllerProvider);
    final hasImported = ref.watch(lastImportResultProvider) != null;
    final error = ref.watch(importSessionProvider.select((s) => s.error));
    ref.listen(importSessionProvider.select((s) => s.lastSummary), (
      _,
      summary,
    ) {
      if (summary != null) _confirm(summary);
    });

    return Padding(
      key: const Key('screen-imports'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pageX,
        vertical: AppSpacing.pageY,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DropTarget(onPickFile: _pickFile, onDropFile: _stage),
          // Without the account list there is nothing to match a statement
          // against, so detection stays silent; this says why.
          if (accounts is AsyncError) ...[
            const SizedBox(height: _lineGap),
            InlineBanner(
              key: const Key('importAccountsErrorBanner'),
              message: l10n.importAccountsUnavailable,
            ),
          ],
          _StatementLines(
            onRemove: _session.remove,
            onImport: _session.importOne,
            onImportAll: _session.importAll,
            onCreateAccount: _createDetectedAccount,
          ),
          if (error != null) ...[
            const SizedBox(height: _lineGap),
            InlineBanner(
              key: const Key('importErrorBanner'),
              message: localizeImportError(l10n, error),
            ),
          ],
          // A card's settlement depends on the history just imported, so its
          // warnings qualify an import's result and wait for one.
          if (hasImported) const CardSettlementWarnings(),
          const SizedBox(height: AppSpacing.section),
          const Expanded(child: ImportHistory()),
        ],
      ),
    );
  }
}

/// The space between the drop target and the selected-file lines, and between
/// two lines (`06-imports.md`: 10 px).
const _lineGap = AppSpacing.sm + AppSpacing.xxs;

/// The statement's account phrased for the account form: a name built from the
/// type and the last digits of the account number, plus the bank's own name for
/// itself. Everything stays editable — the user renames it if they prefer.
AccountPrefill _prefillFrom(
  OfxAccountInfo info,
  AppLocalizations l10n, {
  String? settlementAccountId,
}) {
  final type = accountTypeFromOfx(info.accountType);
  // A card is named "Carte", not after its proposed type: the form asks how the
  // card is debited, and a name spelling out the answer would contradict a
  // user who picks the other one.
  final label = info.isCardStatement
      ? l10n.importCardAccountName
      : type == null
      ? info.institutionLabel
      : accountTypeLabel(l10n, type);
  return AccountPrefill(
    name: [?label, info.maskedNumber].join(' '),
    institution: info.institutionLabel,
    type: type,
    isCardStatement: info.isCardStatement,
    // Bound to the account so the next statement from it matches on identity
    // rather than on how the bank happens to spell its own name.
    ofxAccountId: info.accountNumber.trim(),
    // The statement's own closing balance, so the form asks the user to confirm
    // a figure rather than to remember one — dated, so the form can say which
    // day it belongs to instead of implying it is today's.
    balanceMinor: info.ledgerBalanceMinor,
    balanceAsOf: info.ledgerBalanceAsOf,
    // `CURDEF` — the currency the statement's own figures are in. Read from the
    // file rather than inherited from the profile: the balance just above comes
    // from this statement, and naming it in another currency would misstate it.
    currency: info.currency,
    settlementAccountId: settlementAccountId,
  );
}

/// How a detected account is named on its line: `Boursorama ••4567`, or just
/// the masked number when the file names no bank.
String _detectedAccountLabel(OfxAccountInfo info) =>
    [?info.institutionLabel, info.maskedNumber].join(' ');

/// A per-statement widget key: [base] suffixed with the statement's `ACCTID`,
/// since a file covering several accounts shows one line each. A file naming
/// no account has a single line, keyed by [base] alone.
Key _lineKey(String base, String? statement) =>
    statement == null ? Key(base) : Key('$base-$statement');

/// The drop target of `00` §7: 1 px dashed `lineStrong`, radius 8, padding
/// 18 20; the `file-up` icon, one line of text, one line of help and a
/// secondary « Parcourir ». Clicking anywhere opens the file dialog; dragging
/// a file over it turns the border `accent` on an `accentSoft` ground.
class _DropTarget extends StatefulWidget {
  const _DropTarget({required this.onPickFile, required this.onDropFile});

  final VoidCallback onPickFile;
  final ValueChanged<PickedImportFile> onDropFile;

  @override
  State<_DropTarget> createState() => _DropTargetState();
}

class _DropTargetState extends State<_DropTarget> {
  bool _dragging = false;

  Future<void> _onDrop(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (details.files.isEmpty) return;
    final dropped = details.files.first;
    widget.onDropFile(
      PickedImportFile(name: dropped.name, bytes: await dropped.readAsBytes()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: _onDrop,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const Key('importDropZone'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPickFile,
          child: DashedBorder(
            key: const Key('importDropZoneBorder'),
            color: _dragging ? colors.accent : colors.lineStrong,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.dropTargetX,
                vertical: AppSpacing.dropTargetY,
              ),
              decoration: BoxDecoration(
                color: _dragging ? colors.accentSoft : null,
                borderRadius: BorderRadius.circular(AppRadii.container),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons300.fileUp,
                    size: AppSizes.icon,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.smPlus),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.importDropZoneTitle,
                          style: textTheme.bodyMedium,
                        ),
                        Text(
                          l10n.importDropZoneHint,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.smPlus),
                  AppButton(
                    key: const Key('importBrowseButton'),
                    label: l10n.importBrowse,
                    onPressed: widget.onPickFile,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One line per statement of the selected file, 10 px under the drop target.
/// Renders nothing while no file is selected.
class _StatementLines extends ConsumerWidget {
  const _StatementLines({
    required this.onRemove,
    required this.onImport,
    required this.onImportAll,
    required this.onCreateAccount,
  });

  final ValueChanged<String?> onRemove;
  final ValueChanged<OfxAccountMatch> onImport;
  final VoidCallback onImportAll;
  final ValueChanged<OfxAccountInfo> onCreateAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final file = ref.watch(selectedImportFileProvider);
    final session = ref.watch(importSessionProvider);
    final matches = session.lines;
    if (file == null || matches == null) return const SizedBox.shrink();
    final chosen = ref.watch(chosenImportAccountsProvider);
    final accounts =
        ref.watch(accountsControllerProvider).value ?? const <Account>[];
    final shared = statementsSharingDestination(matches, chosen, accounts);
    // « Importer tout » only means something when the file holds several
    // statements. It then takes the view's one primary, and each line's own
    // « Importer » steps down to secondary (`00` §6: one primary per view).
    final multiple = matches.length > 1;
    final ready = readyImportTargets(matches, chosen, accounts);
    // Disabled while any statement is in flight, so a line being imported
    // on its own is never sent a second time.
    final importingAny = session.importing.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final match in matches)
          Padding(
            padding: const EdgeInsets.only(top: _lineGap),
            child: _StatementLine(
              file: file,
              match: match,
              accounts: accounts,
              sharesDestination: shared.contains(statementKey(match)),
              // Watched, not read: the button turns live the moment detection
              // lands or the user answers the line's select.
              canImport:
                  importTargetFor(match, matches, chosen, accounts) != null,
              isImporting: session.isImporting(statementKey(match)),
              isPrimary: !multiple,
              onRemove: () => onRemove(statementKey(match)),
              onImport: () => onImport(match),
              onCreateAccount: onCreateAccount,
            ),
          ),
        if (multiple)
          Padding(
            padding: const EdgeInsets.only(top: _lineGap),
            child: Align(
              alignment: Alignment.centerRight,
              child: PrimaryButton(
                key: const Key('importAllButton'),
                label: l10n.importAll,
                loadingLabel: l10n.importSubmitting,
                isLoading: session.importingAll,
                // Live while at least one statement can go. Lines still
                // waiting on an answer say so themselves and stay behind.
                onPressed: ready.isEmpty || importingAny ? null : onImportAll,
              ),
            ),
          ),
      ],
    );
  }
}

/// A selected-file line (`06-imports.md`), a banner: `file-text` · file name
/// in Geist Mono · size · hairline · the detection result · ghost « Retirer »
/// · primary « Importer ».
class _StatementLine extends StatelessWidget {
  const _StatementLine({
    required this.file,
    required this.match,
    required this.accounts,
    required this.sharesDestination,
    required this.canImport,
    required this.isImporting,
    required this.isPrimary,
    required this.onRemove,
    required this.onImport,
    required this.onCreateAccount,
  });

  final PickedImportFile file;
  final OfxAccountMatch match;
  final List<Account> accounts;
  final bool sharesDestination;
  final bool canImport;
  final bool isImporting;

  /// Whether the line's « Importer » is the view's primary: only when the
  /// file holds a single statement, since « Importer tout » takes it otherwise.
  final bool isPrimary;
  final VoidCallback onRemove;
  final VoidCallback onImport;
  final ValueChanged<OfxAccountInfo> onCreateAccount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();
    final statement = statementKey(match);
    final unreadable = match is OfxFileUnreadable;

    return InlineBanner.custom(
      key: _lineKey('importStatementLine', statement),
      icon: LucideIcons300.fileText,
      content: Row(
        children: [
          Flexible(
            child: Text(
              file.name,
              key: _lineKey('importStagedFileName', statement),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            l10n.importFileSize(_formatKilobytes(file.bytes.length, locale)),
            style: textTheme.bodyMedium?.copyWith(color: colors.textTertiary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(width: 1, height: AppSpacing.md, color: colors.line),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 3,
            child: _Detection(
              match: match,
              accounts: accounts,
              sharesDestination: sharesDestination,
              isImporting: isImporting,
              onCreateAccount: onCreateAccount,
            ),
          ),
        ],
      ),
      actions: [
        AppButton(
          key: _lineKey('importRemoveFileButton', statement),
          label: l10n.importRemoveFile,
          icon: LucideIcons300.x,
          variant: AppButtonVariant.ghost,
          onPressed: isImporting ? null : onRemove,
        ),
        // An unreadable file has nothing to import: only « Retirer ».
        if (!unreadable)
          AppButton(
            key: _lineKey('importSubmitButton', statement),
            label: l10n.importSubmit,
            loadingLabel: l10n.importSubmitting,
            variant: isPrimary
                ? AppButtonVariant.primary
                : AppButtonVariant.secondary,
            isLoading: isImporting,
            // Disabled until the statement has its own destination. The
            // detection result always says what is missing, so this never
            // reads as an unexplained dead button.
            onPressed: canImport ? onImport : null,
          ),
      ],
    );
  }
}

/// What the line says about the statement's account, and the control that
/// settles it when the file can't.
class _Detection extends ConsumerWidget {
  const _Detection({
    required this.match,
    required this.accounts,
    required this.sharesDestination,
    required this.isImporting,
    required this.onCreateAccount,
  });

  final OfxAccountMatch match;
  final List<Account> accounts;
  final bool sharesDestination;
  final bool isImporting;
  final ValueChanged<OfxAccountInfo> onCreateAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final statement = statementKey(match);

    final (status, control) = switch (match) {
      OfxAccountMatched(:final account) => (
        StatusText(
          key: _lineKey('importDetectedAccountBanner', statement),
          label: l10n.importDetectionRecognised,
          tone: StatusTone.positive,
        ),
        _AccountName(account: account),
      ),
      // The file names a bank the user has several accounts with. Only those
      // candidates are offered: the rest of the list is already ruled out by
      // the file, and showing it would invite filing the statement wrongly.
      OfxAccountAmbiguous(:final info, :final candidates) => (
        AppTooltip(
          message: l10n.importDetectedAccountAmbiguous(
            _detectedAccountLabel(info),
          ),
          child: StatusText(
            key: _lineKey('importAmbiguousAccountBanner', statement),
            label: l10n.importDetectionAmbiguous,
            tone: StatusTone.warning,
          ),
        ),
        _AccountChoice(
          key: _lineKey('importAmbiguousAccountField', statement),
          statement: statement,
          candidates: candidates,
          isImporting: isImporting,
        ),
      ),
      OfxAccountUnmatched(:final info) => (
        StatusText(
          key: _lineKey('importUnknownAccountBanner', statement),
          label: l10n.importDetectedAccountUnknown(_detectedAccountLabel(info)),
          tone: StatusTone.warning,
        ),
        AppButton(
          key: _lineKey('importCreateDetectedAccountButton', statement),
          label: l10n.importCreateDetectedAccount,
          onPressed: isImporting ? null : () => onCreateAccount(info),
        ),
      ),
      // Nothing can be matched or proposed from a file that names no account,
      // so this is the one case where the user picks from every account.
      OfxAccountUnreadable() => (
        AppTooltip(
          message: l10n.importUnreadableAccount,
          child: StatusText(
            key: const Key('importUnreadableAccountBanner'),
            label: l10n.importDetectionNoAccount,
            tone: StatusTone.warning,
          ),
        ),
        accounts.isEmpty
            ? null
            : _AccountChoice(
                key: const Key('importUnreadableAccountField'),
                statement: null,
                candidates: accounts,
                isImporting: isImporting,
              ),
      ),
      OfxFileUnreadable(:final unsupportedFormat) => (
        StatusText(
          key: const Key('importUnreadableFileBanner'),
          label: unsupportedFormat
              ? l10n.importUnsupportedFormat
              : l10n.importFailedNote,
          tone: StatusTone.negative,
        ),
        null,
      ),
    };

    // Two statements pointed at one account: the collision is what the user
    // has to fix, so it replaces the detection message. The select stays, so
    // the line can still be pointed elsewhere.
    final shown = sharesDestination
        ? StatusText(
            key: _lineKey('importSharedDestinationBanner', statement),
            label: l10n.importDuplicateDestination,
            tone: StatusTone.negative,
          )
        : status;
    final keepsControl = !sharesDestination || control is _AccountChoice;

    return Row(
      children: [
        Flexible(child: shown),
        if (keepsControl && control != null) ...[
          const SizedBox(width: AppSpacing.sm),
          Flexible(child: control),
        ],
      ],
    );
  }
}

/// The account a statement resolved to: its monogram and name.
class _AccountName extends StatelessWidget {
  const _AccountName({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MonogramAvatar(name: account.institution),
        const SizedBox(width: AppSpacing.xsPlus),
        Flexible(
          child: Text(
            account.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

/// A 28 px select over [candidates] — the panel's only manual account choice,
/// shown only when a statement could not name its own destination.
class _AccountChoice extends ConsumerWidget {
  const _AccountChoice({
    super.key,
    required this.statement,
    required this.candidates,
    required this.isImporting,
  });

  /// The statement this choice settles — its `ACCTID`, or `null` for a file
  /// that names no account.
  final String? statement;
  final List<Account> candidates;
  final bool isImporting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final chosenId = ref.watch(chosenImportAccountsProvider)[statement];

    return ConstrainedBox(
      // As wide as a toolbar field: the line is a toolbar of its own.
      constraints: const BoxConstraints(maxWidth: AppSizes.searchField),
      child: AppSelect<String?>.toolbar(
        value: chosenId,
        items: [
          // Carried as a real option so the field reads as an unanswered
          // question rather than as a blank well. Re-picking it simply
          // un-answers it, which disables the import again.
          AppSelectItem(value: null, label: l10n.importChooseAccount),
          for (final account in candidates)
            AppSelectItem(
              value: account.id,
              label: account.name,
              leading: MonogramAvatar(name: account.institution),
            ),
        ],
        onChanged: isImporting
            ? null
            : (selected) => ref
                  .read(chosenImportAccountsProvider.notifier)
                  .select(statement, selected),
      ),
    );
  }
}

String _formatKilobytes(int bytes, String locale) =>
    NumberFormat('#,##0.#', locale).format(bytes / 1024);
