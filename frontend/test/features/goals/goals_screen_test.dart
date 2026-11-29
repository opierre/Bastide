import 'dart:convert';
import 'dart:typed_data';

import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_table.dart';
import 'package:bastide/core/widgets/inline_banner.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/features/goals/application/goals_controller.dart';
import 'package:bastide/features/goals/data/goals_repository.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/goals/domain/goal_allocation.dart';
import 'package:bastide/features/goals/presentation/goals_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/goals_fixtures.dart';

/// A 1 × 1 PNG: a picture the banner can show.
final _pngPixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// The panel's own money formatting, so the expectations can't drift from the
/// locale's separators (French uses a narrow no-break space before « € »).
String _money(int amountMinor, {String locale = 'fr'}) =>
    formatAmount(amountMinor: amountMinor, currency: 'EUR', locale: locale);

Widget _wrap({
  required FakeGoalsController controller,
  Locale locale = const Locale('fr'),
  ThemeData? theme,
  List<GoalAllocation> allocations = const [],
  Uint8List? imageBytes,
}) {
  return ProviderScope(
    overrides: [
      goalsControllerProvider.overrideWith(() => controller),
      goalAllocationsProvider.overrideWith((ref, goalId) async => allocations),
      goalImageProvider.overrideWith(
        (ref, image) async => imageBytes ?? _pngPixel,
      ),
    ],
    child: MaterialApp(
      locale: locale,
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: GoalsScreen()),
    ),
  );
}

/// The reference frame of the design, 1440 × 900, less the sidebar.
void _useDesktopSurface(WidgetTester tester, {double width = 1216}) {
  tester.view.physicalSize = Size(width, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Finder _inInspector(Finder finder) => find.descendant(
  of: find.byKey(const Key('goalInspector')),
  matching: finder,
);

void main() {
  testWidgets('selecting a row shows that goal in the inspector', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        controller: FakeGoalsController(initialGoals: specGoals()),
        allocations: [
          testAllocation(goalId: 'g3', amountMinor: 50000),
          testAllocation(
            id: 'al2',
            goalId: 'g3',
            amountMinor: -10000,
            note: 'Retrait',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goalRow-g3')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<AppTableRow>(find.byKey(const Key('goalRow-g3'))).selected,
      isTrue,
    );
    expect(_inInspector(find.text('Voyage Japon')), findsOneWidget);
    // Reached: the done repère, and no « reste » line.
    expect(
      tester
          .widget<RepereMeter>(find.byKey(const Key('goalInspectorMeter-g3')))
          .tone,
      RepereTone.done,
    );
    expect(find.byKey(const Key('goalInspectorRemaining-g3')), findsNothing);
    // Allocations: signed, coloured lines, newest first as served.
    expect(find.text('Allocations'), findsOneWidget);
    expect(find.byKey(const Key('goalAllocate')), findsOneWidget);
    expect(find.byKey(const Key('goalAllocationRow-al1')), findsOneWidget);
    expect(find.text('+${_money(50000)}'), findsOneWidget);
    expect(find.text(_money(-10000)), findsOneWidget);
  });

  testWidgets('removing the image goes through the Changer menu', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = FakeGoalsController(
      initialGoals: [testGoal(imageUpdatedAt: DateTime(2026, 5, 14))],
    );
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goalImageChange')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goalImageRemove')));
    await tester.pumpAndSettle();

    expect(controller.removeImageCalls, ['g1']);
  });

  testWidgets('the archived link lists dimmed rows; one can be unarchived', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = FakeGoalsController(
      initialGoals: [testGoal()],
      archivedGoals: [
        testGoal(id: 'g8', name: 'Vieux projet', status: GoalStatus.archived),
        testGoal(id: 'g9', name: 'Ancien voyage', status: GoalStatus.archived),
      ],
    );
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('2 objectifs archivés'), findsOneWidget);
    expect(find.byKey(const Key('goalRow-g8')), findsNothing);

    await tester.tap(find.byKey(const Key('goalsArchivedToggle')));
    await tester.pumpAndSettle();

    final archived = tester.widget<AppTableRow>(
      find.byKey(const Key('goalRow-g8')),
    );
    expect(archived.dimmed, isTrue);
    expect(
      tester.widget<RepereMeter>(find.byKey(const Key('goalMeter-g8'))).tone,
      RepereTone.muted,
    );

    await tester.tap(find.byKey(const Key('goalRow-g8')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('goalUnarchive')), findsOneWidget);
    expect(find.byKey(const Key('goalArchive')), findsNothing);
    expect(find.byKey(const Key('goalAllocate')), findsNothing);

    await tester.tap(find.byKey(const Key('goalUnarchive')));
    await tester.pumpAndSettle();
    expect(controller.restoreCalls, ['g8']);
  });

  testWidgets('an allocation row deletes after a confirmation', (tester) async {
    _useDesktopSurface(tester);
    final controller = FakeGoalsController(initialGoals: specGoals());
    await tester.pumpWidget(
      _wrap(
        controller: controller,
        allocations: [testAllocation(amountMinor: 30000)],
      ),
    );
    await tester.pumpAndSettle();

    final delete = find.byKey(const Key('goalAllocationDelete-al1'));
    expect(delete, findsOneWidget);
    await tester.tap(delete);
    await tester.pumpAndSettle();

    // The line is named by its date, the 1st written out as French does.
    expect(find.text('Supprimer l’allocation du 1er mai 2026 ?'), findsOne);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('goalAllocationDeleteLead')))
          .data,
      "Le montant mis de côté pour « Fonds d'urgence » baisse de "
      '${_money(30000)}. Vos comptes ne sont pas modifiés.',
    );
    // A destructive confirmation: focus on « Annuler », so Enter deletes
    // nothing by mistake.
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.descendant(
        of: find.byKey(const Key('goalAllocationDeleteCancel')),
        matching: find.byWidget(focused.widget),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('goalAllocationDeleteSubmit')));
    await tester.pumpAndSettle();

    expect(controller.deleteAllocationCalls, [('g1', 'al1')]);
    expect(find.byKey(const Key('goalAllocationDeleteModal')), findsNothing);
  });

  testWidgets('archiving goes through the inspector', (tester) async {
    _useDesktopSurface(tester);
    final controller = FakeGoalsController(initialGoals: specGoals());
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goalArchive')));
    await tester.pumpAndSettle();

    expect(controller.archiveCalls, ['g1']);
    expect(find.text('1 objectif archivé'), findsOneWidget);
  });

  testWidgets('deleting a goal asks for a confirmation first', (tester) async {
    _useDesktopSurface(tester);
    final controller = FakeGoalsController(initialGoals: specGoals());
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goalDelete')));
    await tester.pumpAndSettle();

    expect(find.text('Supprimer l’objectif « Fonds d\'urgence » ?'), findsOne);
    expect(
      tester.widget<Text>(find.byKey(const Key('goalDeleteLead'))).data,
      'Ses allocations et son image seront supprimées. Pour garder son '
      'historique, archivez-le plutôt. Vos comptes ne sont pas modifiés.',
    );
    // A destructive confirmation: focus on « Annuler », so Enter deletes
    // nothing by mistake.
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.descendant(
        of: find.byKey(const Key('goalDeleteCancel')),
        matching: find.byWidget(focused.widget),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('goalDeleteCancel')));
    await tester.pumpAndSettle();
    expect(controller.deleteCalls, isEmpty);
    expect(find.byKey(const Key('goalDeleteModal')), findsNothing);

    await tester.tap(find.byKey(const Key('goalDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goalDeleteSubmit')));
    await tester.pumpAndSettle();

    expect(controller.deleteCalls, ['g1']);
    expect(find.byKey(const Key('goalDeleteModal')), findsNothing);
  });

  testWidgets('over-allocation is neutral, states the delta, and closes', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        controller: FakeGoalsController(
          initialGoals: [
            testGoal(progressMinor: 2445000, targetMinor: 3000000),
          ],
          savingsAccounts: [testSavingsAccount(balanceMinor: 2210000)],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final banner = find.byKey(const Key('goalsOverAllocationBanner'));
    final widget = tester.widget<InlineBanner>(banner);
    expect(widget.tone, BannerTone.info);
    expect(
      widget.message,
      'Vous avez réservé ${_money(235000)} de plus que le total de vos '
      'comptes d’épargne.',
    );

    await tester.tap(
      find.descendant(of: banner, matching: find.byType(IconButton)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('goalsOverAllocationBanner')), findsNothing);
    expect(find.byKey(const Key('goalRow-g1')), findsOneWidget);
  });

  testWidgets('English copy and formats', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        controller: FakeGoalsController(initialGoals: specGoals()),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reserved across 4 goals'), findsOneWidget);
    expect(find.text('Reached in April 2026'), findsWidgets);
    expect(find.text('No deadline'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed load says so and offers a retry', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(controller: FakeGoalsController(loadError: Exception('down'))),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Impossible de charger vos objectifs. Rien n’a été modifié.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('goalsRetryButton')), findsOneWidget);
  });
}
