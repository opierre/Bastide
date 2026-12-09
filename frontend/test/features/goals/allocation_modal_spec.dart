import 'package:bastide/features/goals/presentation/allocation_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/goals_api.dart';
import '../../support/goals_fixtures.dart';
import '../../support/pump_panel.dart';

Widget _wrap({
  required GoalsApi goals,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) {
  return panelApp(
    Scaffold(
      body: AllocationModal(goal: testGoal(name: 'Voyage Japon')),
    ),
    api: goals.api,
    locale: locale,
    theme: theme,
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

  testWidgets('a withdrawal larger than the envelope is refused', (
    tester,
  ) async {
    final goals = GoalsApi(FakeApi());
    goals.api.fail(
      'POST',
      '/goals/:id/allocations',
      code: 'GOAL_ALLOCATION_OVERDRAWN',
    );
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('allocationAmount')), '-900');
    await tester.enterText(
      find.byKey(const Key('allocationDate')),
      '01/05/2026',
    );
    await tester.tap(find.byKey(const Key('allocationSubmit')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Cette opération ferait passer l’objectif sous zéro : il ne peut pas contenir moins que rien.',
      ),
      findsOne,
    );
  });
}
