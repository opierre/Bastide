import 'dart:typed_data';

import 'package:bastide/core/session/current_user_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/auth/domain/auth_user.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/goals/presentation/goal_form_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/goals_fixtures.dart';

/// Records what the form asked the controller to create, without a network.
class _RecordingGoalsController extends FakeGoalsController {
  _RecordingGoalsController() : super(initialGoals: const []);

  final createCalls = <(String, int, DateTime?)>[];

  @override
  Future<Goal> create({
    required String name,
    required int targetMinor,
    DateTime? targetDate,
    Uint8List? image,
  }) async {
    createCalls.add((name, targetMinor, targetDate));
    return testGoal(name: name, targetMinor: targetMinor, progressMinor: 0);
  }
}

Widget _wrap({
  required _RecordingGoalsController controller,
  Locale locale = const Locale('fr'),
  Goal? initial,
}) {
  return ProviderScope(
    overrides: [
      goalsControllerProvider.overrideWith(() => controller),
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
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: GoalFormModal(initial: initial)),
    ),
  );
}

void main() {
  testWidgets('creating sends the name, the target and the date', (
    tester,
  ) async {
    final controller = _RecordingGoalsController();
    await tester.pumpWidget(_wrap(controller: controller));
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

    expect(controller.createCalls, [
      ('Voyage Japon', 400000, DateTime(2026, 6)),
    ]);
  });

  testWidgets('the target date is optional and the target must be positive', (
    tester,
  ) async {
    final controller = _RecordingGoalsController();
    await tester.pumpWidget(_wrap(controller: controller));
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
    expect(controller.createCalls, isEmpty);

    await tester.enterText(find.byKey(const Key('goalFormTarget')), '10000');
    await tester.tap(find.byKey(const Key('goalFormSubmit')));
    await tester.pumpAndSettle();

    // No date is a goal with no deadline, not a validation failure.
    expect(controller.createCalls, [("Fonds d'urgence", 1000000, null)]);
  });

  testWidgets('editing loads the deadline as a month', (tester) async {
    final controller = _RecordingGoalsController();
    await tester.pumpWidget(
      _wrap(
        controller: controller,
        initial: testGoal(targetDate: DateTime(2028, 6, 30)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Modifier l’objectif'), findsOneWidget);
    expect(find.text('06/2028'), findsOneWidget);
  });
}
