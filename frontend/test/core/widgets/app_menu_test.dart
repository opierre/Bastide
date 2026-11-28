import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/app_menu.dart';
import 'package:bastide/core/widgets/app_popover.dart';
import 'package:bastide/core/widgets/motion/appear_transition.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'host.dart';

const _panel = Key('appMenuPanel');

void main() {
  late List<String> log;

  setUp(() => log = []);

  Widget menu({List<Widget>? children, MenuController? controller}) =>
      AppMenuAnchor(
        controller: controller,
        alignmentOffset: const Offset(0, AppSpacing.xs),
        onClose: () => log.add('closed'),
        menuChildren:
            children ??
            [
              AppMenuItem(
                key: const Key('rename'),
                label: 'Renommer',
                onPressed: () => log.add('rename'),
              ),
              AppMenuItem(
                label: 'Supprimer',
                destructive: true,
                onPressed: () => log.add('delete'),
              ),
            ],
        builder: (context, controller, _) => TextButton(
          key: const Key('anchor'),
          autofocus: true,
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: const Text('Plus'),
        ),
      );

  double opacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(_panel),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  double top(WidgetTester tester) => tester.getTopLeft(find.byKey(_panel)).dy;

  Future<void> open(
    WidgetTester tester, {
    Widget? child,
    ThemeData? theme,
  }) async {
    await pumpHost(tester, child ?? menu(), theme: theme);
    await tester.tap(find.byKey(const Key('anchor')));
    await tester.pump();
  }

  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  group('AppMenuAnchor', () {
    testWidgets('the panel drops 4 px under its anchor in the popover box', (
      tester,
    ) async {
      await open(tester);
      await tester.pumpAndSettle();
      final anchor = tester.getRect(find.byKey(const Key('anchor')));
      final panel = tester.getRect(find.byKey(_panel));
      expect(panel.left, anchor.left);
      expect(panel.top, anchor.bottom + AppSpacing.xs);

      final box = tester.widget<Container>(find.byKey(_panel));
      final ground = box.decoration! as BoxDecoration;
      final edge = box.foregroundDecoration! as BoxDecoration;
      expect(ground.color, AppColors.dark.surface);
      expect(ground.boxShadow, AppColors.dark.shadow);
      expect(ground.borderRadius, BorderRadius.circular(AppRadii.container));
      expect((edge.border! as Border).top.color, AppColors.dark.lineStrong);
      // Rows sit inside the 4 px padding.
      expect(
        tester.getTopLeft(find.byKey(const Key('rename'))) - panel.topLeft,
        const Offset(AppSpacing.xs, AppSpacing.xs),
      );
    });

    testWidgets('follows the light theme', (tester) async {
      await open(tester, theme: AppTheme.light);
      await tester.pumpAndSettle();
      final box = tester.widget<Container>(find.byKey(_panel));
      expect((box.decoration! as BoxDecoration).color, AppColors.light.surface);
    });

    testWidgets('comes in over enter, rising 4 px', (tester) async {
      await open(tester);
      expect(opacity(tester), 0);
      final start = top(tester);

      await tester.pump(AppMotion.enter ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      expect(
        top(tester),
        inExclusiveRange(start - AppearTransition.distance, start),
      );

      await tester.pump(AppMotion.enter ~/ 2);
      expect(opacity(tester), 1);
      expect(top(tester), start - AppearTransition.distance);
    });

    testWidgets('a chosen row closes the menu: it leaves over exit, then '
        'reports closed', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      final rest = top(tester);

      await tester.tap(find.text('Renommer'));
      await tester.pump();
      expect(log, ['rename']);
      await tester.pump();

      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      expect(
        top(tester),
        inExclusiveRange(rest, rest + AppearTransition.distance),
      );
      // A leaving panel takes no click.
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(
                    of: find.byKey(_panel),
                    matching: find.byType(IgnorePointer),
                  )
                  .first,
            )
            .ignoring,
        isTrue,
      );
      expect(log, ['rename']);

      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), 0);
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);
      expect(log, ['rename', 'closed']);
    });

    testWidgets('Escape and a click outside close it the same way', (
      tester,
    ) async {
      await open(tester);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);

      await tester.tap(find.byKey(const Key('anchor')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);
      expect(log, ['closed', 'closed']);
    });

    testWidgets('reopening while it leaves brings it back', (tester) async {
      final controller = MenuController();
      await open(tester, child: menu(controller: controller));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(AppMotion.exit ~/ 2);
      controller.open();
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsOneWidget);
      expect(opacity(tester), 1);
    });

    testWidgets('reduced motion: both fades stay, nothing travels', (
      tester,
    ) async {
      reduceMotion(tester);
      await open(tester);
      final rest = top(tester);
      await tester.pump(AppMotion.enter ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      expect(top(tester), rest);
      await tester.pump(AppMotion.enter ~/ 2);
      expect(opacity(tester), 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      expect(top(tester), rest);
      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), 0);
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);
    });

    testWidgets('a submenu opens beside its row; a row in it closes both', (
      tester,
    ) async {
      await open(
        tester,
        child: menu(
          children: [
            AppSubmenuItem(
              key: const Key('card'),
              label: 'Carte X4821',
              menuChildren: [
                AppMenuItem(
                  key: const Key('archive'),
                  label: 'Archiver',
                  onPressed: () => log.add('archive'),
                ),
              ],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('card')));
      await tester.pumpAndSettle();
      final row = tester.getRect(find.byKey(const Key('card')));
      final archive = tester.getRect(find.byKey(const Key('archive')));
      expect(archive.left, greaterThan(row.right));
      expect(archive.top, row.top);

      await tester.tap(find.byKey(const Key('archive')));
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);
      expect(log, ['archive', 'closed']);
    });
  });

  group('showAppPopover', () {
    const popover = Key('appPopoverPanel');

    double popoverOpacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.byKey(popover),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    double popoverTop(WidgetTester tester) =>
        tester.getTopLeft(find.byKey(popover)).dy;

    Future<void> openPopover(WidgetTester tester) async {
      await pumpHost(
        tester,
        Builder(
          builder: (context) => TextButton(
            key: const Key('anchor'),
            onPressed: () => showAppPopover<void>(
              anchorContext: context,
              width: 230,
              builder: (_) => const Text('Alimentation'),
            ),
            child: const Text('Catégorie'),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('anchor')));
      await tester.pump();
    }

    for (final reduced in [false, true]) {
      testWidgets('appears over enter and leaves over exit '
          '(${reduced ? 'reduced' : 'full'} motion)', (tester) async {
        if (reduced) reduceMotion(tester);
        await openPopover(tester);
        final start = popoverTop(tester);
        final travel = reduced ? 0.0 : AppearTransition.distance;

        await tester.pump(AppMotion.enter ~/ 2);
        expect(popoverOpacity(tester), inExclusiveRange(0, 1));
        await tester.pump(AppMotion.enter ~/ 2);
        expect(popoverOpacity(tester), 1);
        expect(popoverTop(tester), start - travel);
        final anchor = tester.getRect(find.byKey(const Key('anchor')));
        expect(popoverTop(tester), anchor.bottom + AppSpacing.xs);
        expect(tester.getSize(find.byKey(popover)).width, 230);

        // A click outside closes it.
        await tester.tapAt(const Offset(4, 4));
        await tester.pump();
        await tester.pump(AppMotion.exit ~/ 2);
        expect(popoverOpacity(tester), inExclusiveRange(0, 1));
        await tester.pump(AppMotion.exit ~/ 2);
        expect(popoverOpacity(tester), 0);
        await tester.pumpAndSettle();
        expect(find.byKey(popover), findsNothing);
      });
    }
  });

  group('PopoverLayout', () {
    const window = Size(400, 300);
    const panel = Size(120, 100);

    Offset place(Rect anchor, {bool beside = false}) => PopoverLayout(
      anchor: anchor,
      textDirection: TextDirection.ltr,
      offset: const Offset(0, AppSpacing.xs),
      beside: beside,
    ).getPositionForChild(window, panel);

    test('under the anchor when it fits', () {
      expect(place(const Rect.fromLTWH(40, 20, 80, 28)), const Offset(40, 52));
    });

    test('above the anchor when it does not fit below', () {
      expect(
        place(const Rect.fromLTWH(40, 240, 80, 28)),
        const Offset(40, 240 - AppSpacing.xs - 100),
      );
    });

    test('kept inside the window', () {
      expect(place(const Rect.fromLTWH(360, 20, 30, 28)).dx, 400 - 8 - 120);
    });

    test('a submenu goes to the other side when there is no room', () {
      expect(place(const Rect.fromLTWH(20, 40, 100, 28), beside: true).dx, 120);
      expect(
        place(const Rect.fromLTWH(220, 40, 100, 28), beside: true).dx,
        100,
      );
    });
  });
}
