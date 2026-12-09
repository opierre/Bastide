import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/clock/clock_provider.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/simulator/application/simulator_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/fake_api.dart';
import '../../support/fake_backend.dart';
import '../../support/mortgages_api.dart';
import '../../support/mortgages_fixtures.dart';
import '../../support/settings_api.dart';
import '../../support/simulator_fixtures.dart';

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

Widget _app(FakeApi api) => ProviderScope(
  overrides: [
    backendControllerProvider.overrideWith(ReadyBackendController.new),
    tokenStoreProvider.overrideWithValue(MemoryTokenStore()..token = 'tok-1'),
    apiClientProvider.overrideWithValue(api),
    clockProvider.overrideWithValue(() => mortgagesToday),
  ],
  child: const BastideApp(),
);

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

String _field(WidgetTester tester, String key) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;

/// Opens Simulateur without settling: its price field's cursor blinks.
Future<void> _openSimulator(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav/simulations')));
  await tester.pump();
  await tester.pump();
  await tester.pump(
    SimulatorController.debounce + const Duration(milliseconds: 50),
  );
  await tester.pump();
}

void main() {
  testWidgets('declaring an income through the Simulateur link keeps the '
      'simulation and shows its ratio', (tester) async {
    useDesktopSurface(tester);
    final api = FakeApi();
    serveSignedInApp(api, _user);
    int? income;
    api
      ..reply('GET', '/simulations', <Object>[])
      ..on(
        'GET',
        '/mortgages/summary',
        (_) => householdJson(
          monthlyIncomeMinor: income,
          incomeSource: income == null ? 'unknown' : 'declared',
        ),
      )
      ..on(
        'POST',
        '/simulations/compute',
        (_) => resultJson(
          debtRatioBps: income == null ? null : 3084,
          withinRatio: income == null ? null : true,
          maxBorrowableMinor: income == null ? null : 32292849,
          availableInstalmentMinor: income == null ? null : 161000,
        ),
      )
      ..on('PATCH', '/settings', (call) {
        income = call.json['declared_monthly_income_minor'] as int?;
        return settingsJson({'declared_monthly_income_minor': income});
      });
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _openSimulator(tester);

    await tester.enterText(find.byKey(const Key('simulatorPrice')), '300000');
    await tester.enterText(find.byKey(const Key('simulatorRate')), '3,45');
    await tester.pump(
      SimulatorController.debounce + const Duration(milliseconds: 50),
    );
    await tester.pump();
    final price = _field(tester, 'simulatorPrice');
    await tester.tap(find.byKey(const Key('hcsfDeclareIncome')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('settingsIncomeField')),
        matching: find.byType(EditableText),
      ),
      '4600',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _openSimulator(tester);

    expect(_field(tester, 'simulatorPrice'), price);
    expect(_field(tester, 'simulatorRate'), '3,45');
    expect(
      _text(tester, 'hcsfRatioValue'),
      AppFormats.forLocale('fr').percent(3084),
    );
  });

  testWidgets('a loan added in Crédits is counted when Simulateur comes back', (
    tester,
  ) async {
    useDesktopSurface(tester);
    final api = FakeApi();
    serveSignedInApp(api, _user);
    final loans = MortgagesApi(api);
    api
      ..reply('GET', '/simulations', <Object>[])
      ..reply('POST', '/simulations/compute', resultJson())
      // After MortgagesApi: a later route wins. The charge follows the loans.
      ..on(
        'GET',
        '/mortgages/summary',
        (_) => {
          ...mortgageSummaryJson(
            testMortgageSummary(activeCount: loans.mortgages.length),
          ),
          'monthly_charge_minor': loans.mortgages.isEmpty ? 0 : 90000,
        },
      );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _openSimulator(tester);
    expect(
      _text(tester, 'simulatorIncludeExistingSub'),
      'Aucun crédit en cours à ajouter',
    );

    await tester.tap(find.byKey(const Key('nav/mortgages')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addMortgageButton')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('mortgageFormLabel')),
      'Travaux',
    );
    await tester.enterText(
      find.byKey(const Key('mortgageFormLender')),
      'Banque du Port',
    );
    await tester.enterText(
      find.byKey(const Key('mortgageFormPrincipal')),
      '15000',
    );
    await tester.enterText(find.byKey(const Key('mortgageFormRate')), '4,90');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('mortgageFormFirstPayment')),
        matching: find.byType(EditableText),
      ),
      '01/03/2025',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mortgageFormSubmit')));
    await tester.pumpAndSettle();
    expect(loans.created, hasLength(1));

    await _openSimulator(tester);
    expect(
      _text(tester, 'simulatorIncludeExistingSub'),
      'Ajoute ${AppFormats.forLocale('fr').money(90000, currency: 'EUR')} '
      'par mois à la lecture',
    );
  });
}
