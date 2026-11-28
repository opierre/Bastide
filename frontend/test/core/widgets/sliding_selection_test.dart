import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/app_segmented.dart';
import 'package:bastide/core/widgets/app_tabs.dart';
import 'package:bastide/core/widgets/app_toggle.dart';
import 'package:bastide/core/widgets/motion/sliding_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'host.dart';

const dark = AppColors.dark;

/// Holds a control's value, so a tap or a key press re-renders it the way a
/// screen's controller would.
class _Holder<T> extends StatefulWidget {
  const _Holder({required this.initial, required this.builder});

  final T initial;
  final Widget Function(T value, ValueChanged<T> onChanged) builder;

  @override
  State<_Holder<T>> createState() => _HolderState<T>();
}

class _HolderState<T> extends State<_Holder<T>> {
  late T _value = widget.initial;

  @override
  Widget build(BuildContext context) =>
      widget.builder(_value, (v) => setState(() => _value = v));
}

/// [child] with the OS « reduce motion » setting on when [reduced].
Widget _motion(Widget child, {required bool reduced}) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: child,
  ),
);

final _indicator = find.byType(SlidingIndicator);

/// Strictly between [from] and [to] on the horizontal axis.
Matcher _between(Rect from, Rect to) => predicate<Rect?>(
  (r) => r != null && r.left > from.left && r.left < to.left,
  'between ${from.left} and ${to.left}',
);

void main() {
  group('AppSegmented', () {
    Widget segmented({bool reduced = false}) => _motion(
      _Holder<String>(
        initial: 'system',
        builder: (value, onChanged) => AppSegmented<String>(
          segments: const [
            AppSegment(value: 'system', label: 'Système', key: Key('s')),
            AppSegment(value: 'light', label: 'Clair', key: Key('l')),
            AppSegment(value: 'dark', label: 'Sombre', key: Key('d')),
          ],
          value: value,
          onChanged: onChanged,
        ),
      ),
      reduced: reduced,
    );

    Rect slot(WidgetTester tester, String key) =>
        slotRect(tester, find.byKey(Key(key)));
    Rect? thumb(WidgetTester tester) => markOf(tester, _indicator, dark.hover);

    testWidgets('one thumb at rest on the selected segment', (tester) async {
      await pumpHost(tester, segmented());
      expect(thumb(tester), rectMoreOrLessEquals(slot(tester, 's')));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the thumb slides over move; the labels change at once', (
      tester,
    ) async {
      await pumpHost(tester, segmented());
      final from = slot(tester, 's');
      final to = slot(tester, 'd');

      await tester.tap(find.text('Sombre'));
      await tester.pump();
      expect(thumb(tester), rectMoreOrLessEquals(from));
      expect(tester.widget<Text>(find.text('Sombre')).style?.color, dark.text);
      expect(
        tester.widget<Text>(find.text('Système')).style?.color,
        dark.textSecondary,
      );

      await tester.pump(AppMotion.move ~/ 2);
      expect(thumb(tester), _between(from, to));

      await tester.pump(AppMotion.move ~/ 2);
      expect(thumb(tester), rectMoreOrLessEquals(to));
    });

    testWidgets('reduced motion: the thumb jumps', (tester) async {
      await pumpHost(tester, segmented(reduced: true));
      await tester.tap(find.text('Sombre'));
      await tester.pump();
      expect(thumb(tester), rectMoreOrLessEquals(slot(tester, 'd')));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a keyboard selection slides the same way', (tester) async {
      await pumpHost(tester, segmented());
      final from = slot(tester, 's');
      final to = slot(tester, 'l');

      // Tab onto the second segment, then Enter.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(AppMotion.move ~/ 2);
      expect(thumb(tester), _between(from, to));

      await tester.pumpAndSettle();
      expect(thumb(tester), rectMoreOrLessEquals(to));
    });
  });

  group('AppTabs', () {
    Widget tabs({bool reduced = false}) => _motion(
      SizedBox(
        width: 600,
        child: _Holder<int>(
          initial: 0,
          builder: (value, onChanged) => AppTabs<int>(
            tabs: const [
              AppTab(value: 0, label: 'Toutes', count: '12'),
              AppTab(value: 1, label: 'À revoir'),
              AppTab(value: 2, label: 'Virements internes'),
            ],
            value: value,
            onChanged: onChanged,
          ),
        ),
      ),
      reduced: reduced,
    );

    /// The 2 px band at the bottom of tab [i].
    Rect band(WidgetTester tester, int i) {
      final tab = slotRect(tester, find.byKey(Key('appTab-$i')));
      return Rect.fromLTRB(tab.left, tab.bottom - 2, tab.right, tab.bottom);
    }

    Rect? underline(WidgetTester tester) =>
        markOf(tester, _indicator, dark.text);

    testWidgets('one underline at rest under the selected tab', (tester) async {
      await pumpHost(tester, tabs());
      expect(underline(tester), rectMoreOrLessEquals(band(tester, 0)));
    });

    testWidgets('the underline slides and resizes over move', (tester) async {
      await pumpHost(tester, tabs());
      final from = band(tester, 0);
      final to = band(tester, 2);

      await tester.tap(find.text('Virements internes'));
      await tester.pump();
      expect(underline(tester), rectMoreOrLessEquals(from));

      await tester.pump(AppMotion.move ~/ 2);
      final mid = underline(tester);
      expect(mid, _between(from, to));
      expect(mid!.width, isNot(moreOrLessEquals(from.width)));
      expect(mid.width, isNot(moreOrLessEquals(to.width)));

      await tester.pump(AppMotion.move ~/ 2);
      expect(underline(tester), rectMoreOrLessEquals(to));
    });

    testWidgets('reduced motion: the underline jumps', (tester) async {
      await pumpHost(tester, tabs(reduced: true));
      await tester.tap(find.text('À revoir'));
      await tester.pump();
      expect(underline(tester), rectMoreOrLessEquals(band(tester, 1)));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a keyboard selection slides the same way', (tester) async {
      await pumpHost(tester, tabs());
      final from = band(tester, 0);
      final to = band(tester, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(AppMotion.move ~/ 2);
      expect(underline(tester), _between(from, to));

      await tester.pumpAndSettle();
      expect(underline(tester), rectMoreOrLessEquals(to));
    });
  });

  group('AppToggle', () {
    Widget toggle({bool reduced = false}) => _motion(
      _Holder<bool>(
        initial: false,
        builder: (value, onChanged) =>
            AppToggle(value: value, onChanged: onChanged),
      ),
      reduced: reduced,
    );

    const off = Rect.fromLTWH(0, 0, AppToggle.knob, AppToggle.knob);
    const on = Rect.fromLTWH(AppToggle.knob, 0, AppToggle.knob, AppToggle.knob);

    Rect? knob(WidgetTester tester) => markOf(tester, _indicator, dark.bg);
    Color? track(WidgetTester tester) =>
        decorationOf(tester, find.byKey(const Key('appToggleTrack'))).color;

    testWidgets('at rest the knob sits at its end', (tester) async {
      await pumpHost(tester, toggle());
      expect(knob(tester), off);
      expect(track(tester), dark.lineStrong);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the knob slides over toggle, the track colour with it', (
      tester,
    ) async {
      await pumpHost(tester, toggle());
      await tester.tap(find.byType(AppToggle));
      await tester.pump();
      expect(knob(tester), off);

      await tester.pump(AppMotion.toggle ~/ 2);
      expect(knob(tester), _between(off, on));
      final mid = track(tester);
      expect(mid, isNot(dark.lineStrong));
      expect(mid, isNot(dark.accent));

      await tester.pump(AppMotion.toggle ~/ 2);
      expect(knob(tester), on);
      expect(track(tester), dark.accent);
    });

    testWidgets('reduced motion: the knob and the colour jump', (tester) async {
      await pumpHost(tester, toggle(reduced: true));
      await tester.tap(find.byType(AppToggle));
      await tester.pump();
      expect(knob(tester), on);
      expect(track(tester), dark.accent);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a keyboard toggle slides the same way', (tester) async {
      await pumpHost(tester, toggle());
      // Focus and activation on one frame: showing the focus ring must not
      // reset the knob's slide.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await tester.pump(AppMotion.toggle ~/ 2);
      expect(knob(tester), _between(off, on));

      await tester.pumpAndSettle();
      expect(knob(tester), on);
      expect(track(tester), dark.accent);
    });
  });
}
