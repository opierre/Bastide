import 'dart:convert';

import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/widgets/app_table.dart';
import 'package:bastide/core/widgets/repere_meter.dart';
import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/goals/domain/goal_allocation.dart';
import 'package:bastide/features/goals/presentation/goals_screen.dart';
import 'package:bastide/features/imports/application/imports_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/goals_api.dart';
import '../../support/goals_fixtures.dart';
import '../../support/imports_api.dart';
import '../../support/keyboard.dart';
import '../../support/pump_panel.dart';

/// A 1 × 1 PNG: a picture the banner can show.
final _pngPixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// The panel's own money formatting, so the expectations can't drift from the
/// locale's separators (French uses a narrow no-break space before « € »).
String _money(int amountMinor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(amountMinor, currency: 'EUR');

Widget _wrap({
  required GoalsApi goals,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
  List<GoalAllocation> allocations = const [],
  Uint8List? imageBytes,
}) {
  goals.api
    ..on(
      'GET',
      '/goals/:id/allocations',
      (_) => [for (final allocation in allocations) allocationJson(allocation)],
    )
    ..on(
      'GET',
      '/goals/:id/image',
      (_) => ApiBytesResponse(bytes: imageBytes ?? _pngPixel, headers: {}),
    );
  return panelApp(
    const Scaffold(body: GoalsScreen()),
    api: goals.api,
    locale: locale,
    theme: theme,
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
        goals: GoalsApi(FakeApi(), goals: specGoals()),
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

  testWidgets('Tab reaches a goal row and Enter opens it', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(goals: GoalsApi(FakeApi(), goals: specGoals())),
    );
    await tester.pumpAndSettle();

    await tabTo(tester, find.byKey(const Key('goalRow-g3')));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(_inInspector(find.text('Voyage Japon')), findsOneWidget);
  });

  testWidgets('the archived link lists dimmed rows; one can be unarchived', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final goals = GoalsApi(
      FakeApi(),
      goals: [testGoal()],
      archived: [
        testGoal(id: 'g8', name: 'Vieux projet', status: GoalStatus.archived),
        testGoal(id: 'g9', name: 'Ancien voyage', status: GoalStatus.archived),
      ],
    );
    await tester.pumpWidget(_wrap(goals: goals));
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
    expect(goals.restoredIds, ['g8']);
  });

  testWidgets('an allocation row deletes after a confirmation', (tester) async {
    _useDesktopSurface(tester);
    final goals = GoalsApi(FakeApi(), goals: specGoals());
    await tester.pumpWidget(
      _wrap(goals: goals, allocations: [testAllocation(amountMinor: 30000)]),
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

    expect(goals.deletedAllocations, [('g1', 'al1')]);
    expect(find.byKey(const Key('goalAllocationDeleteModal')), findsNothing);
  });

  testWidgets(
    'deleting a deposit that would empty the goal below zero is refused',
    (tester) async {
      _useDesktopSurface(tester);
      final goals = GoalsApi(FakeApi(), goals: specGoals());
      goals.api.fail(
        'DELETE',
        '/goals/:id/allocations/:allocationId',
        code: 'GOAL_ALLOCATION_OVERDRAWN',
      );
      await tester.pumpWidget(
        _wrap(goals: goals, allocations: [testAllocation(amountMinor: 30000)]),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('goalAllocationDelete-al1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('goalAllocationDeleteSubmit')));
      await tester.pumpAndSettle();

      // Refused like any panel write: the banner says why, the line stays.
      expect(find.byKey(const Key('goalAllocationDeleteModal')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('goalsActionError')),
          matching: find.text(
            'Cette opération ferait passer l’objectif sous zéro : il ne peut '
            'pas contenir moins que rien.',
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('deleting a goal asks for a confirmation first', (tester) async {
    _useDesktopSurface(tester);
    final goals = GoalsApi(FakeApi(), goals: specGoals());
    await tester.pumpWidget(_wrap(goals: goals));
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
    expect(goals.deletedIds, isEmpty);
    expect(find.byKey(const Key('goalDeleteModal')), findsNothing);

    await tester.tap(find.byKey(const Key('goalDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goalDeleteSubmit')));
    await tester.pumpAndSettle();

    expect(goals.deletedIds, ['g1']);
    expect(find.byKey(const Key('goalDeleteModal')), findsNothing);
  });

  testWidgets('a refused delete lands in the banner; the table stays', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final goals = GoalsApi(FakeApi(), goals: specGoals());
    goals.api.fail('DELETE', '/goals/:id', code: 'GOAL_NOT_FOUND');
    await tester.pumpWidget(_wrap(goals: goals));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goalDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goalDeleteSubmit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('goalDeleteModal')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('goalsActionError')),
        matching: find.text('Cet objectif n’existe plus.'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('goalRow-g1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('inlineBannerDismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('goalsActionError')), findsNothing);
  });

  testWidgets(
    'an import crediting the savings account clears the over-allocation '
    'warning, the archived list still open',
    (tester) async {
      _useDesktopSurface(tester);
      final goals = GoalsApi(
        FakeApi(),
        goals: [testGoal(progressMinor: 120000)],
        archived: [
          testGoal(id: 'g8', name: 'Vieux projet', status: GoalStatus.archived),
        ],
        savingsAccounts: const [
          SavingsAccount(id: 's1', balanceMinor: 100000, currency: 'EUR'),
        ],
      );
      ImportsApi(goals.api, importResult: landedImport(accountId: 's1'));
      await tester.pumpWidget(_wrap(goals: goals));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('goalsArchivedToggle')));
      await tester.pumpAndSettle();

      final banner = find.byKey(const Key('goalsOverAllocationBanner'));
      expect(
        find.descendant(
          of: banner,
          matching: find.textContaining(_money(20000)),
        ),
        findsOneWidget,
      );

      // The import lands elsewhere and credits 500,00 to the savings account.
      goals.api.reply('GET', '/accounts', [
        {
          'id': 's1',
          'type': 'savings',
          'archived': false,
          'balance_minor': 150000,
          'currency': 'EUR',
        },
      ]);
      await ProviderScope.containerOf(tester.element(find.byType(GoalsScreen)))
          .read(importsControllerProvider.notifier)
          .importFile(
            accountId: 's1',
            file: PickedImportFile(name: 'releve.ofx', bytes: Uint8List(0)),
          );
      await tester.pumpAndSettle();

      expect(banner, findsNothing);
      expect(find.byKey(const Key('goalRow-g8')), findsOneWidget);
    },
  );

  testWidgets('English copy and formats', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(
        goals: GoalsApi(FakeApi(), goals: specGoals()),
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
    await tester.pumpWidget(_wrap(goals: GoalsApi(FakeApi(), failLoad: true)));
    await tester.pumpAndSettle();

    expect(
      find.text('Impossible de charger vos objectifs. Rien n’a été modifié.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('goalsRetryButton')), findsOneWidget);
  });
}
