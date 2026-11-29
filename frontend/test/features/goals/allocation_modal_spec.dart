import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/goals/presentation/allocation_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/goals_api.dart';
import '../../support/goals_fixtures.dart';

Widget _wrap({
  required GoalsApi goals,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(goals.api)],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: AllocationModal(goal: testGoal(name: 'Voyage Japon')),
      ),
    ),
  );
}

void main() {
  testWidgets('a negative amount is a withdrawal on the same ledger', (
    tester,
  ) async {
    final goals = GoalsApi(FakeApi());
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('allocationAmount')), '-150');
    await tester.enterText(
      find.byKey(const Key('allocationDate')),
      '01/05/2026',
    );
    await tester.enterText(
      find.byKey(const Key('allocationNote')),
      'Billets de train',
    );
    await tester.tap(find.byKey(const Key('allocationSubmit')));
    await tester.pumpAndSettle();

    expect(goals.allocated.single.$1, 'g1');
    expect(goals.allocated.single.$2, {
      'amount_minor': -15000,
      'allocated_on': '2026-05-01',
      'note': 'Billets de train',
    });
  });

  testWidgets('an amount of zero is refused', (tester) async {
    final goals = GoalsApi(FakeApi());
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('allocationAmount')), '0');
    await tester.tap(find.byKey(const Key('allocationSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Saisissez un montant différent de zéro.'), findsOne);
    expect(goals.allocated, isEmpty);
  });
}
