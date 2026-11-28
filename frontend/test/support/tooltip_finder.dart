import 'package:bastide/core/widgets/app_tooltip.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the [AppTooltip]s whose message is [message] (or matches it, for a
/// [RegExp]): the app's tooltips are its own, so `find.byTooltip`, which
/// looks for Material's, finds none of them.
Finder findTooltip(Pattern message) => find.byWidgetPredicate(
  (widget) =>
      widget is AppTooltip &&
      switch (message) {
        RegExp() => message.hasMatch(widget.message ?? ''),
        _ => widget.message == message,
      },
  description: 'AppTooltip "$message"',
);
