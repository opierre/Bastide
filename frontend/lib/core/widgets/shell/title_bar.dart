part of 'app_shell.dart';

/// The 48 px title bar (`00` §5): title, contextual controls and, on
/// Windows and Linux, the window controls against the right edge, with no
/// right padding so Fermer meets the window corner. Its empty stretch moves
/// the window; the title, the crumb and the controls sit above that area and
/// take the pointer themselves.
class _TitleBar extends ConsumerWidget {
  const _TitleBar({super.key, required this.title, required this.actions});

  final Widget title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final systemButtons = ref.watch(systemWindowButtonsProvider);
    return Container(
      height: AppSizes.titleBar,
      color: context.colors.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The hairline is drawn first so the window controls, 48 px tall,
          // cover it as they meet the corner.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 1,
            child: ColoredBox(color: context.colors.line),
          ),
          const Positioned.fill(
            child: WindowDragArea(key: Key('titleBarDragArea')),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: AppSpacing.lg,
              end: systemButtons ? AppSpacing.lg : 0,
            ),
            child: Row(
              children: [
                // The controls keep their designed size and the title takes
                // what is left, ellipsizing first.
                Expanded(child: title),
                for (final (index, action) in actions.indexed) ...[
                  SizedBox(
                    width: index == 0 ? AppSpacing.smPlus : AppSpacing.sm,
                  ),
                  action,
                ],
                if (!systemButtons) ...[
                  if (actions.isNotEmpty) const SizedBox(width: AppSpacing.sm),
                  const WindowControls(key: Key('windowControls')),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
