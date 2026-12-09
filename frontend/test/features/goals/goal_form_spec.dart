import 'package:bastide/features/auth/application/current_user_provider.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/goals/presentation/goal_form_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/goals_api.dart';
import '../../support/goals_fixtures.dart';
import '../../support/pump_panel.dart';

Widget _wrap({
  required GoalsApi goals,
  Locale locale = const Locale('fr'),
  Goal? initial,
}) {
  return panelApp(
    Scaffold(body: GoalFormModal(initial: initial)),
    api: goals.api,
    locale: locale,
    overrides: [
      currentUserProvider.overrideWithValue(
        const AuthUser(
          id: 'u1',
          email: 'chloe@example.com',
          displayName: 'Chloé Dubois',
          locale: 'fr',
          currency: 'EUR',
        ),
      ),
    ],
  );
}

void main() {
  testWidgets('creating sends the name, the target and the date', (
    tester,
  ) async {
    final goals = GoalsApi(FakeApi());
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    // A goal has no account, so the form never asks for one.
    expect(find.text('Compte'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('goalFormName')),
      'Voyage Japon',
    );
    await tester.enterText(find.byKey(const Key('goalFormTarget')), '4000');
    await tester.enterText(find.byKey(const Key('goalFormDate')), '06/2026');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goalFormSubmit')));
    await tester.pumpAndSettle();

    final created = goals.created.single;
    expect(
      (created['name'], created['target_minor'], created['target_date']),
      ('Voyage Japon', 400000, '2026-06-01'),
    );
  });

  testWidgets('the target date is optional and the target must be positive', (
    tester,
  ) async {
    final goals = GoalsApi(FakeApi());
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('goalFormName')),
      "Fonds d'urgence",
    );
    await tester.enterText(find.byKey(const Key('goalFormTarget')), '0');
    await tester.enterText(find.byKey(const Key('goalFormDate')), '');
    await tester.tap(find.byKey(const Key('goalFormSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Saisissez un montant supérieur à zéro.'), findsOneWidget);
    expect(goals.created, isEmpty);

    await tester.enterText(find.byKey(const Key('goalFormTarget')), '10000');
    await tester.tap(find.byKey(const Key('goalFormSubmit')));
    await tester.pumpAndSettle();

    // No date is a goal with no deadline, not a validation failure.
    final created = goals.created.single;
    expect(
      (created['name'], created['target_minor'], created['target_date']),
      ("Fonds d'urgence", 1000000, null),
    );
  });

  for (final (locale, typed, kept, minor) in [
    (const Locale('fr'), '1,005', '1,00', 100),
    (const Locale('en'), '2.675', '2.67', 267),
  ]) {
    testWidgets('a third decimal is refused, so the target saved is the one '
        'shown (${locale.languageCode})', (tester) async {
      final goals = GoalsApi(FakeApi());
      await tester.pumpWidget(_wrap(goals: goals, locale: locale));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('goalFormName')), 'Vélo');
      final target = find.byKey(const Key('goalFormTarget'));
      await tester.enterText(target, kept);
      await tester.enterText(target, typed);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: target, matching: find.text(kept)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('goalFormSubmit')));
      await tester.pumpAndSettle();

      expect(goals.created.single['target_minor'], minor);
    });
  }

  testWidgets('a refused save stays in the form, which stays open', (
    tester,
  ) async {
    final goals = GoalsApi(FakeApi());
    goals.api.fail('POST', '/goals', code: 'VALIDATION_ERROR');
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('goalFormName')),
      'Voyage Japon',
    );
    await tester.enterText(find.byKey(const Key('goalFormTarget')), '4000');
    await tester.tap(find.byKey(const Key('goalFormSubmit')));
    await tester.pumpAndSettle();

    expect(goals.created, hasLength(1));
    expect(find.byKey(const Key('goalFormModal')), findsOneWidget);
    expect(find.text('Vérifiez les informations saisies.'), findsOneWidget);
  });

  testWidgets('editing loads the deadline as a month', (tester) async {
    await tester.pumpWidget(
      _wrap(
        goals: GoalsApi(FakeApi()),
        initial: testGoal(targetDate: DateTime(2028, 6, 30)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Modifier l’objectif'), findsOneWidget);
    expect(find.text('06/2028'), findsOneWidget);
  });

  testWidgets('emptying the deadline removes it', (tester) async {
    final goal = testGoal(targetDate: DateTime(2028, 6, 30));
    final goals = GoalsApi(FakeApi(), goals: [goal]);
    await tester.pumpWidget(_wrap(goals: goals, initial: goal));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('goalFormDate')), '');
    await tester.tap(find.byKey(const Key('goalFormSubmit')));
    await tester.pumpAndSettle();

    final body = goals.api.lastBody('PATCH', '/goals/:id');
    expect(body.containsKey('target_date'), isTrue);
    expect(body['target_date'], isNull);
    expect(goals.goals.single['target_date'], isNull);
  });
}
