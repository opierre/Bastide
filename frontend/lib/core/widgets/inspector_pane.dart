import 'package:flutter/material.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'motion/appear_transition.dart';

/// The inspector pane of `docs/design/00-design-system.md` §7: the right
/// pane, 440 px, on `rail` behind a left `line` hairline, padding 24; its
/// [blocks] 16 px apart, separated by hairlines. It shows the row selected
/// in the list on its left (Transactions, Objectifs, Placements).
///
/// When [selection] changes, the new content replaces the old at once: the
/// pane never blanks (`00` §13). Content opening into an empty pane fades
/// in through [InspectorSlot], not here. The pane itself never moves.
class InspectorPane extends StatelessWidget {
  const InspectorPane({
    super.key,
    required this.selection,
    required this.blocks,
    this.header,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
  });

  /// Identifies what the pane shows: the selected row's id.
  final Object selection;

  final List<Widget> blocks;

  /// Drawn edge to edge above the padded blocks, ignoring the padding: the
  /// goal banner (`11-goals.md`).
  final Widget? header;

  /// Around the blocks; 24 on every side unless a panel spec says otherwise.
  final EdgeInsetsGeometry padding;

  /// Between two blocks, on either side of their hairline.
  static const blockGap = AppSpacing.md;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: AppSizes.inspector,
      decoration: BoxDecoration(
        color: colors.rail,
        border: Border(left: BorderSide(color: colors.line)),
      ),
      // Keyed by the selection so another row starts at the top, drawn in
      // the same frame as the old one leaves.
      child: SingleChildScrollView(
        key: ValueKey(selection),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < blocks.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: blockGap),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: colors.line,
                        ),
                      ),
                    blocks[i],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where a panel's inspector sits: its [content] when a row is selected,
/// else its [empty] ground (`00` §13 Inspector).
///
/// Content opening into the empty pane fades in over `enter` while the empty
/// ground fades out over `exit`; the content leaving does the reverse. Moving
/// from one selected row to another keeps the same content in place, so the
/// pane never blanks. The first paint draws whatever is there, without a fade,
/// and reduced motion keeps the fades.
class InspectorSlot extends StatelessWidget {
  const InspectorSlot({super.key, required this.content, required this.empty});

  /// The selected row's inspector; null when nothing is selected.
  final Widget? content;

  /// The pane's ground when nothing is selected.
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    final spec = MotionSpec.of(context);
    final content = this.content;
    return AnimatedSwitcher(
      duration: spec.duration(MotionKind.appear),
      reverseDuration: spec.duration(MotionKind.leave),
      transitionBuilder: (child, animation) => AppearTransition.driven(
        animation: animation,
        travel: false,
        child: child,
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.topStart,
        fit: StackFit.passthrough,
        children: [...previous, ?current],
      ),
      // Keyed on whether a row is selected, not on which: another row only
      // updates the content.
      child: content == null
          ? KeyedSubtree(key: const ValueKey(false), child: empty)
          : KeyedSubtree(key: const ValueKey(true), child: content),
    );
  }
}
