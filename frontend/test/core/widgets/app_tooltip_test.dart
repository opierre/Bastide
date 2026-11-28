import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/app_tooltip.dart';
import 'package:bastide/core/widgets/motion/appear_transition.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'host.dart';

const _tooltip = Key('appTooltip');
const _wait = Duration(milliseconds: 500);
const _dismiss = Duration(milliseconds: 100);

void main() {
  Widget target({String? message = 'Exporter mes règles', Key? key}) =>
      AppTooltip(
        message: message,
        child: SizedBox(key: key ?? const Key('target'), width: 40, height: 28),
      );

  double opacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(_tooltip),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  double top(WidgetTester tester) => tester.getTopLeft(find.byKey(_tooltip)).dy;

  Future<TestGesture> pointer(WidgetTester tester) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    return gesture;
  }

  for (final reduced in [false, true]) {
    final mode = reduced ? 'reduced' : 'full';

    testWidgets('waits 500 ms, appears over enter and leaves over exit '
        '($mode motion)', (tester) async {
      if (reduced) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      await pumpHost(tester, target());
      final mouse = await pointer(tester);
      await mouse.moveTo(tester.getCenter(find.byKey(const Key('target'))));
      await tester.pump(_wait - const Duration(milliseconds: 1));
      expect(find.byKey(_tooltip), findsNothing);

      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      final start = top(tester);
      expect(opacity(tester), 0);
      await tester.pump(AppMotion.enter ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      await tester.pump(AppMotion.enter ~/ 2);
      expect(opacity(tester), 1);
      final rest = top(tester);
      expect(start - rest, reduced ? 0 : AppearTransition.distance);

      await mouse.moveTo(Offset.zero);
      await tester.pump(_dismiss);
      await tester.pump();
      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), inExclusiveRange(0, 1));
      expect(
        top(tester),
        reduced
            ? rest
            : inExclusiveRange(rest, rest + AppearTransition.distance),
      );
      await tester.pump(AppMotion.exit ~/ 2);
      expect(opacity(tester), 0);
      await tester.pumpAndSettle();
      expect(find.byKey(_tooltip), findsNothing);
    });
  }

  testWidgets('drawn in the theme tooltip box, dark and light', (tester) async {
    for (final (theme, colors) in [
      (AppTheme.dark, AppColors.dark),
      (AppTheme.light, AppColors.light),
    ]) {
      await pumpHost(tester, target(), theme: theme);
      final mouse = await pointer(tester);
      await mouse.moveTo(tester.getCenter(find.byKey(const Key('target'))));
      await tester.pump(_wait);
      await tester.pumpAndSettle();
      final box = decorationOf(tester, find.byKey(_tooltip));
      expect(box.color, colors.surface);
      expect((box.border! as Border).top.color, colors.lineStrong);
      expect(box.boxShadow, colors.shadow);
      expect(
        DefaultTextStyle.of(
          tester.element(find.text('Exporter mes règles')),
        ).style.fontSize,
        12,
      );
      // Under the target, as Material places it.
      expect(
        top(tester),
        greaterThan(tester.getRect(find.byKey(const Key('target'))).bottom),
      );
      await mouse.removePointer();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a press before the wait is over cancels it', (tester) async {
    await pumpHost(tester, target());
    final mouse = await pointer(tester);
    await mouse.moveTo(tester.getCenter(find.byKey(const Key('target'))));
    await tester.pump(_wait ~/ 2);
    await mouse.down(tester.getCenter(find.byKey(const Key('target'))));
    await mouse.up();
    await tester.pump(_wait);
    expect(find.byKey(_tooltip), findsNothing);
  });

  testWidgets('one at a time', (tester) async {
    await pumpHost(
      tester,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          target(message: 'Précédent', key: const Key('a')),
          const SizedBox(width: 80),
          target(message: 'Suivant', key: const Key('b')),
        ],
      ),
    );
    final mouse = await pointer(tester);
    await mouse.moveTo(tester.getCenter(find.byKey(const Key('a'))));
    await tester.pump(_wait);
    await tester.pumpAndSettle();
    expect(find.text('Précédent'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.byKey(const Key('b'))));
    await tester.pump(_wait);
    await tester.pumpAndSettle();
    expect(find.text('Précédent'), findsNothing);
    expect(find.text('Suivant'), findsOneWidget);
  });

  testWidgets('announces its message; with none it is the child alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpHost(tester, target());
    expect(
      tester.getSemantics(find.byKey(const Key('target'))),
      matchesSemantics(tooltip: 'Exporter mes règles'),
    );
    await pumpHost(tester, target(message: null));
    expect(
      find.descendant(
        of: find.byType(AppTooltip),
        matching: find.byType(MouseRegion),
      ),
      findsNothing,
    );
    semantics.dispose();
  });
}
