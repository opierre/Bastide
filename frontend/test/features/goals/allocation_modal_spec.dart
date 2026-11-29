import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/goals/presentation/allocation_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/goals_fixtures.dart';

Widget _wrap({
  required FakeGoalsController controller,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [goalsControllerProvider.overrideWith(() => controller)],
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
    final controller = FakeGoalsController(initialGoals: const []);
    await tester.pumpWidget(_wrap(controller: controller));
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

    expect(controller.allocateCalls, [
      ('g1', -15000, DateTime(2026, 5, 1), 'Billets de train'),
    ]);
  });

  testWidgets('an amount of zero is refused', (tester) async {
    final controller = FakeGoalsController(initialGoals: const []);
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('allocationAmount')), '0');
    await tester.tap(find.byKey(const Key('allocationSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Saisissez un montant différent de zéro.'), findsOne);
    expect(controller.allocateCalls, isEmpty);
  });
}
