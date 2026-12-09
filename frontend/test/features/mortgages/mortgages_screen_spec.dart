import 'package:bastide/core/clock/clock_provider.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/router/routes.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/features/imports/application/imports_controller.dart';
import 'package:bastide/features/mortgages/domain/mortgage.dart';
import 'package:bastide/features/mortgages/presentation/mortgages_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_api.dart';
import '../../support/imports_api.dart';
import '../../support/mortgages_api.dart';
import '../../support/mortgages_fixtures.dart';
import '../../support/pump_panel.dart';

/// The panel's own money formatting, so expectations can't drift from the
/// locale's separators (French uses a narrow no-break space before « € »).
String _money(int amountMinor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(amountMinor, currency: 'EUR');

/// The panel's own percent formatting, for the same reason.
String _pct(int bps, {int digits = 1}) =>
    AppFormats.forLocale('fr').percent(bps, digits: digits);

/// The panel as the shell lays it out: the title and the title-bar controls
/// above the content region. Routed, so « Déclarer un revenu » can leave for
/// Paramètres.
Widget _wrap({
  required MortgagesApi controller,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) {
  final router = GoRouter(
    initialLocation: AppRoutes.mortgages,
    routes: [
      GoRoute(
        path: AppRoutes.mortgages,
        builder: (context, state) => const Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: MortgagesTitle()),
                  MortgagesTopBarActions(),
                ],
              ),
              Expanded(child: MortgagesScreen()),
            ],
          ),
        ),
      ),
      GoRoute(
        path: '/settings',
        // Prints the location it was opened at, so a test can tell the
        // Revenu déclaré deep link from a plain visit.
        builder: (context, state) => Scaffold(
          body: Text(state.uri.toString(), key: const Key('settingsRoute')),
        ),
      ),
    ],
  );
  return routedPanelApp(
    router,
    api: controller.api,
    locale: locale,
    theme: theme,
    overrides: [clockProvider.overrideWithValue(() => mortgagesToday)],
  );
}

/// The 1440×900 desktop frame the design targets.
void _useDesktopSurface(WidgetTester tester, {double width = 1440}) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

MortgagesApi _twoLoans({MortgageSummary? summary}) => MortgagesApi(
  FakeApi(),
  mortgages: [testMortgage(), testWorksLoan()],
  summary: summary,
);

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  group('summary line', () {
    testWidgets('leads with the charge, then the outstanding principal', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(controller: _twoLoans()));
      await tester.pumpAndSettle();

      expect(_text(tester, 'mortgagesMonthlyCharge'), _money(150625));
      expect(
        _text(tester, 'mortgagesChargeCaption'),
        '2 échéances le 1\u00A0juin 2026, assurance comprise',
      );
      expect(_text(tester, 'mortgagesTotalOutstanding'), _money(23412921));
      expect(
        _text(tester, 'mortgagesOutstandingCaption'),
        'sur ${_money(25500000)} · ${_pct(818)} remboursés',
      );
      // No tinted hero, no card: the figures are set in type.
      expect(find.byKey(const Key('debtRatioCard')), findsNothing);
    });
  });

  group('loans table', () {
    testWidgets('prints the same figures in English', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(controller: _twoLoans(), locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      expect(_text(tester, 'loanLender-m1'), 'BNP · 300\u00A0months');
      expect(_text(tester, 'loanRate-m1'), '3.45%');
      expect(_text(tester, 'loanRepaid-m1'), '7.3% · 267 instalments left');
      expect(_text(tester, 'loanEnd-m1'), 'Aug 2048');
      expect(
        _text(tester, 'mortgagesChargeCaption'),
        '2 instalments on June\u00A01, 2026, insurance included',
      );
    });

    testWidgets('a row opens the loan detail with its crumb and « Modifier »', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(controller: _twoLoans()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('addMortgageButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('loanRow-m1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mortgageDetail')), findsOneWidget);
      expect(find.byKey(const Key('mortgageDetailTitle')), findsOneWidget);
      expect(_text(tester, 'titleBarCrumb'), 'Crédits');
      expect(_text(tester, 'titleBarTitle'), 'Appartement Lyon 3e');
      expect(find.byKey(const Key('addMortgageButton')), findsNothing);
      final edit = tester.widget<AppButton>(
        find.byKey(const Key('mortgageDetailEdit')),
      );
      expect(edit.variant, AppButtonVariant.secondary);
      expect(edit.label, 'Modifier');

      // The crumb leads back to the list.
      await tester.tap(find.byKey(const Key('titleBarCrumb')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('loansTable')), findsOneWidget);
    });
  });

  testWidgets('no loans shows the empty state without summary or chart', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(controller: MortgagesApi(FakeApi())));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mortgagesEmptyState')), findsOneWidget);
    expect(find.text('Aucun crédit enregistré'), findsOneWidget);
    expect(
      find.text(
        'Ajoutez un emprunt pour suivre son coût, son échéancier et votre '
        'taux d’endettement.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('mortgagesEmptyCta')), findsOneWidget);
    expect(find.byKey(const Key('mortgagesSummaryLine')), findsNothing);
    expect(find.byKey(const Key('trajectorySection')), findsNothing);
  });

  testWidgets('on a ledger income, an import re-reads the debt ratio', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final loans = _twoLoans();
    ImportsApi(loans.api, importResult: landedImport());
    // Two months of imports: too few for a ledger income, so no ratio yet.
    var ledgerMonths = 2;
    loans.api.on(
      'GET',
      '/mortgages/summary',
      (_) => mortgageSummaryJson(
        ledgerMonths < 3
            ? testMortgageSummary(
                debtRatioBps: null,
                monthlyIncomeMinor: null,
                incomeSource: IncomeSource.unknown,
              )
            : testMortgageSummary(incomeSource: IncomeSource.ledger),
      ),
    );
    await tester.pumpWidget(_wrap(controller: loans));
    await tester.pumpAndSettle();
    expect(_text(tester, 'ratioValue'), '—');

    ledgerMonths = 3;
    await ProviderScope.containerOf(
          tester.element(find.byType(MortgagesScreen)),
        )
        .read(importsControllerProvider.notifier)
        .importFile(
          accountId: 'a1',
          file: PickedImportFile(name: 'releve.ofx', bytes: Uint8List(0)),
        );
    await tester.pumpAndSettle();

    expect(
      _text(tester, 'ratioValue'),
      AppFormats.forLocale('fr').percent(3274),
    );
  });

  testWidgets('a load failure shows the retry state', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(controller: MortgagesApi(FakeApi(), failLoad: true)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mortgagesErrorText')), findsOneWidget);
    expect(find.byKey(const Key('mortgagesRetryButton')), findsOneWidget);
  });
}
