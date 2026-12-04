import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/mortgages/application/mortgages_controller.dart';
import 'package:bastide/features/mortgages/domain/mortgage.dart';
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

const _user = AuthUser(
  id: 'u1',
  email: 'ada@example.com',
  displayName: 'Ada',
  locale: 'fr',
  currency: 'EUR',
);

/// The whole app on a backend whose loans summary follows the declared
/// income: no ratio until one is declared, then the ratio on it.
FakeApi _backend() {
  final api = FakeApi();
  serveSignedInApp(api, _user);
  MortgagesApi(api, mortgages: [testMortgage(), testWorksLoan()]);
  int? income;
  api
    ..on('PATCH', '/settings', (call) {
      income = call.json['declared_monthly_income_minor'] as int?;
      return settingsJson({'declared_monthly_income_minor': income});
    })
    ..on(
      'GET',
      '/mortgages/summary',
      (_) => mortgageSummaryJson(
        income == null
            ? testMortgageSummary(
                debtRatioBps: null,
                monthlyIncomeMinor: null,
                incomeSource: IncomeSource.unknown,
              )
            : testMortgageSummary(monthlyIncomeMinor: income),
      ),
    );
  return api;
}

void main() {
  testWidgets(
    'declaring an income in Paramètres updates the loans debt ratio',
    (tester) async {
      useDesktopSurface(tester);
      final api = _backend();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendControllerProvider.overrideWith(ReadyBackendController.new),
            tokenStoreProvider.overrideWithValue(
              MemoryTokenStore()..token = 'tok-1',
            ),
            apiClientProvider.overrideWithValue(api),
            mortgagesTodayProvider.overrideWithValue(() => mortgagesToday),
          ],
          child: const BastideApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav/mortgages')));
      await tester.pumpAndSettle();

      // No income known yet: no ratio, and a way to declare one.
      expect(
        tester.widget<Text>(find.byKey(const Key('ratioValue'))).data,
        '—',
      );
      await tester.tap(find.byKey(const Key('ratioDeclareIncomeButton')));
      await tester.pumpAndSettle();

      final field = find.descendant(
        of: find.byKey(const Key('settingsIncomeField')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, '4600');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(api.lastBody('PATCH', '/settings'), {
        'declared_monthly_income_minor': 460000,
      });

      await tester.tap(find.byKey(const Key('nav/mortgages')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('ratioValue'))).data,
        AppFormats.forLocale('fr').percent(3274),
      );
    },
  );
}
