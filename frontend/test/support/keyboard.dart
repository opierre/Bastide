import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Presses Tab until keyboard focus lands on [target] or inside it, as a
/// keyboard user walks the page; fails when Tab never gets there.
Future<void> tabTo(WidgetTester tester, Finder target) async {
  final element = tester.element(target);
  for (var i = 0; i < 200; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused is! Element) continue;
    var inside = identical(focused, element);
    focused.visitAncestorElements((ancestor) {
      inside = inside || identical(ancestor, element);
      return !inside;
    });
    if (inside) return;
  }
  fail('Tab never reached $target');
}
