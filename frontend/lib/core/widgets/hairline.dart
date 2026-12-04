import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// The horizontal 1 px `line` hairline (`docs/design/00-design-system.md`
/// §1.2), across the full width it is given. The vertical one between two
/// summary items is [SummaryHairline].
class Hairline extends StatelessWidget {
  const Hairline({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: context.colors.line);
}

/// The break between two blocks of a page (`00` §1.2): [gap], a [Hairline],
/// then [gap] again. 24 px in the content region; a panel spec may set
/// another gap (the inspector's 16, the Simulateur reading pane's 11), never
/// drop the hairline.
class SectionBreak extends StatelessWidget {
  const SectionBreak({super.key, this.gap = AppSpacing.section});

  final double gap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: gap),
    child: const Hairline(),
  );
}
