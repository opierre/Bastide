import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../../core/clock/clock_provider.dart';
import '../../../core/panels/panel_writes.dart';
import '../../../core/selection/selection.dart';
import '../data/mortgages_repository.dart';
import '../domain/mortgage.dart';
import '../domain/schedule_row.dart';

/// Everything the Crédits list renders: the loans, the server-computed summary,
/// the filter they were fetched under, and the last action the server refused.
@immutable
class MortgagesState implements PanelState<MortgagesState> {
  const MortgagesState({
    required this.mortgages,
    required this.summary,
    this.statusFilter,
    this.actionError,
  });

  final List<Mortgage> mortgages;
  final MortgageSummary summary;

  /// `null` is the API's default view: every loan but the archived ones.
  final MortgageStatus? statusFilter;
  @override
  final Object? actionError;

  /// The kind of the loan a trajectory end marker belongs to — the chart labels
  /// « fin prêt travaux », and the marker itself carries only an id and a label.
  MortgageKind? kindOf(String mortgageId) {
    for (final mortgage in mortgages) {
      if (mortgage.id == mortgageId) return mortgage.kind;
    }
    return null;
  }

  @override
  MortgagesState withActionError(Object? error) => MortgagesState(
    mortgages: mortgages,
    summary: summary,
    statusFilter: statusFilter,
    actionError: error,
  );

  /// The status filter is a fetch parameter, which the load already carries.
  @override
  MortgagesState keepViewFlags(MortgagesState previous) => this;
}

/// The Crédits panel's state: the loan list and the summary, loaded together and
/// re-read together after every write.
///
/// The summary is never adjusted locally. Every figure on it — the charge, the
/// outstanding, the ratio, the trajectory — is the engine's,
/// and a client that patched it from the rows it holds would be a second
/// amortisation implementation.
class MortgagesController extends AsyncNotifier<MortgagesState>
    with ActionErrors<MortgagesState>, PanelWrites<MortgagesState> {
  MortgagesRepository get _repository => ref.read(mortgagesRepositoryProvider);

  @override
  Future<MortgagesState> build() {
    // With no declared income, the debt ratio runs on the ledger's income.
    // In place, so the status filter stays.
    ref.reloadOn(const {
      DataChange.income,
      DataChange.ledger,
    }, refresh: (_) => unawaited(silentReload()));
    return _load(null);
  }

  @override
  Future<MortgagesState> load() => _load(state.value?.statusFilter);

  /// Every loan write moves the liabilities Synthèse subtracts.
  @override
  void afterWrite() => ref.reportChange(DataChange.balances);

  Future<MortgagesState> _load(MortgageStatus? status) async {
    final mortgages = await _repository.list(status: status);
    final summary = await _repository.summary();
    return MortgagesState(
      mortgages: mortgages,
      summary: summary,
      statusFilter: status,
    );
  }

  Future<void> refresh() async {
    final status = state.value?.statusFilter;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _load(status));
  }

  /// Narrows the list to one status, or back to the default view.
  Future<void> setStatusFilter(MortgageStatus? status) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _load(status));
  }

  /// Declares a loan. Failures are rethrown: the form is still open and shows
  /// them inline, beside the number the user has to change.
  Future<MortgageDetail> create(LoanDraft draft) =>
      formWrite(() => _repository.create(draft));

  /// Edits a loan's declared inputs. Like [create], failures reach the form.
  Future<MortgageDetail> updateLoan(String mortgageId, LoanDraft draft) =>
      formWrite(() async {
        final updated = await _repository.update(mortgageId, draft);
        ref.invalidate(mortgageDetailProvider(mortgageId));
        return updated;
      });

  /// Archives a loan: it leaves the list and every aggregate of the summary.
  /// Rethrown, since the confirmation that asked for it is still on screen.
  Future<void> archive(String mortgageId) => formWrite(() async {
    await _repository.archive(mortgageId);
    ref.invalidate(mortgageDetailProvider(mortgageId));
  });

  /// Brings an archived loan back to active; a refusal lands in the banner.
  Future<void> restore(String mortgageId) => panelWrite(() async {
    await _repository.setStatus(mortgageId, MortgageStatus.active);
    ref.invalidate(mortgageDetailProvider(mortgageId));
  });
}

final mortgagesControllerProvider =
    AsyncNotifierProvider<MortgagesController, MortgagesState>(
      MortgagesController.new,
    );

/// Which loan the panel is showing in detail, or `null` for the list.
///
/// Panel state rather than a route: the detail is a state of this panel — same
/// chrome, same top-bar controls, an iris back link (`12-credits.md` frame ②).
final selectedMortgageProvider = NotifierProvider<SelectionNotifier, String?>(
  SelectionNotifier.new,
);

/// One loan with its cost totals, plus the interest still due after today.
final mortgageDetailProvider =
    FutureProvider.family<MortgageDetailView, String>((ref, mortgageId) async {
      final repository = ref.watch(mortgagesRepositoryProvider);
      final today = ref.watch(clockProvider)();
      final detail = await repository.detail(mortgageId);
      final interestStillDue = await repository.interestDueAfter(
        mortgageId,
        today,
      );
      return MortgageDetailView(
        detail: detail,
        interestStillDueMinor: interestStillDue,
      );
    });

/// The year the amortisation table is showing, for one loan's span of years.
///
/// Opens on the year of the current instalment; the YearSwitcher's chevrons
/// step one year and its strip jumps. Always clamped to the loan's own years —
/// there is nothing before the first instalment or after the last.
class ScheduleYearController extends Notifier<int> {
  ScheduleYearController(this.years);

  final ScheduleYears years;

  @override
  int build() => years.openingYear;

  void step(int delta) => state = years.clamp(state + delta);

  void select(int year) => state = years.clamp(year);
}

final scheduleYearControllerProvider =
    NotifierProvider.family<ScheduleYearController, int, ScheduleYears>(
      ScheduleYearController.new,
    );

/// One calendar year of one loan's schedule — the page the table draws.
final scheduleWindowProvider =
    FutureProvider.family<ScheduleYear, ({String mortgageId, int year})>((
      ref,
      window,
    ) {
      return ref
          .watch(mortgagesRepositoryProvider)
          .scheduleYear(window.mortgageId, window.year);
    });

/// The loan form's live reading pane (summary line and yearly projection).
///
/// Fed by a debounced `POST /simulations/compute` — stateless and free to call —
/// never by a payment formula written in Dart (one engine). `null` means
/// there is nothing to compute yet; a later request supersedes any answer still
/// in flight, so a slow response can't overwrite a newer one.
class LoanInstalmentPreview extends Notifier<AsyncValue<ComputedInstalment>?> {
  static const debounce = Duration(milliseconds: 350);

  Timer? _timer;
  int _generation = 0;

  @override
  AsyncValue<ComputedInstalment>? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  void clear() {
    _timer?.cancel();
    _generation++;
    state = null;
  }

  void request({
    required int principalMinor,
    required int annualRateBps,
    required int insuranceMonthlyMinor,
    required int termMonths,
    required int upfrontFeesMinor,
  }) {
    _timer?.cancel();
    final generation = ++_generation;
    _timer = Timer(debounce, () async {
      final result = await AsyncValue.guard(
        () => ref
            .read(mortgagesRepositoryProvider)
            .compute(
              principalMinor: principalMinor,
              annualRateBps: annualRateBps,
              insuranceMonthlyMinor: insuranceMonthlyMinor,
              termMonths: termMonths,
              upfrontFeesMinor: upfrontFeesMinor,
            ),
      );
      if (!ref.mounted || generation != _generation) return;
      state = result;
    });
  }
}

final loanInstalmentPreviewProvider =
    NotifierProvider.autoDispose<
      LoanInstalmentPreview,
      AsyncValue<ComputedInstalment>?
    >(LoanInstalmentPreview.new);

/// The properties a loan can be linked to, for the form's property select.
final loanPropertiesProvider = FutureProvider<List<LoanProperty>>((ref) {
  return ref.watch(mortgagesRepositoryProvider).listProperties();
});
