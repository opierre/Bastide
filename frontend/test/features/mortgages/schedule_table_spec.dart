import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/features/mortgages/application/mortgages_controller.dart';
import 'package:bastide/features/mortgages/domain/mortgage.dart';
import 'package:bastide/features/mortgages/presentation/mortgages_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/mortgages_fixtures.dart';

String _money(int amountMinor) =>
    formatAmount(amountMinor: amountMinor, currency: 'EUR', locale: 'fr');

class _DetailOpen extends SelectedMortgage {
  @override
  String? build() => 'm1';
}

/// The panel opened on the crédit immobilier's detail, as frame ② draws it.
Widget _wrap({List<int>? requestedYears}) {
  return ProviderScope(
    overrides: [
      mortgagesControllerProvider.overrideWith(
        () => FakeMortgagesController(initialMortgages: [testMortgage()]),
      ),
      mortgagesTodayProvider.overrideWithValue(() => mortgagesToday),
      selectedMortgageProvider.overrideWith(_DetailOpen.new),
      mortgageDetailProvider.overrideWith(
        (ref, id) async => MortgageDetailView(
          detail: testDetail(),
          interestStillDueMinor: 9240674,
        ),
      ),
      scheduleWindowProvider.overrideWith((ref, window) async {
        requestedYears?.add(window.year);
        return testScheduleYear(year: window.year);
      }),
    ],
    child: MaterialApp(
      locale: const Locale('fr'),
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: MortgagesScreen()),
    ),
  );
}

/// The 1440×900 frame the design targets, as every panel test in the app pumps
/// it — the screen as the page body.
const _frame = Size(1440, 900);

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = _frame;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  testWidgets('a year renders its twelve rows and the API totals in the foot', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();

    final window = testScheduleYear();
    for (final row in window.rows) {
      expect(find.byKey(Key('scheduleRow-${row.ordinal}')), findsOneWidget);
    }

    // Insurance has its own column, apart from interest and principal.
    final row = window.rows.first;
    expect(_text(tester, 'scheduleInterest-${row.ordinal}'), _money(64140));
    expect(_text(tester, 'schedulePrincipal-${row.ordinal}'), _money(55367));
    expect(_text(tester, 'scheduleInsurance-${row.ordinal}'), _money(2880));
    expect(_text(tester, 'scheduleTotal-${row.ordinal}'), _money(122387));

    expect(_text(tester, 'scheduleFootInterest'), _money(766782));
    expect(_text(tester, 'scheduleFootPrincipal'), _money(667302));
    expect(_text(tester, 'scheduleFootInsurance'), _money(34560));
    expect(_text(tester, 'scheduleFootTotal'), _money(1468644));
    expect(
      _text(tester, 'scheduleFootOutstanding'),
      'au 31\u00A0déc. 2026 : ${_money(21862220)}',
    );
    expect(find.text('Total 2026'), findsOneWidget);
    expect(
      _text(tester, 'scheduleSubtitle'),
      'Année 4 sur 26 · 12 échéances · l’assurance est comptée à part',
    );
  });

  testWidgets('the YearSwitcher opens on the current year, steps, and jumps', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final requested = <int>[];
    await tester.pumpWidget(_wrap(requestedYears: requested));
    await tester.pumpAndSettle();

    expect(_text(tester, 'yearSwitcherLabel'), '2026');
    expect(requested, [2026]);
    expect(find.byKey(const Key('yearSwitcherSelect')), findsOneWidget);

    await tester.tap(find.byKey(const Key('yearSwitcherNext')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'yearSwitcherLabel'), '2027');
    expect(find.text('Total 2027'), findsOneWidget);

    // The select lists every year of the loan, first to last.
    await tester.tap(find.byKey(const Key('yearSwitcherSelect')));
    await tester.pumpAndSettle();
    expect(find.text('2023'), findsOneWidget);
    expect(find.text('2048'), findsOneWidget);
    await tester.tap(find.text('2024'));
    await tester.pumpAndSettle();
    expect(_text(tester, 'yearSwitcherLabel'), '2024');
    expect(requested, [2026, 2027, 2024]);
  });
}
