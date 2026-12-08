part of 'app_shell.dart';

/// A link back to the parent of the page a title names: « Comptes / ».
class TitleBarCrumb {
  const TitleBarCrumb({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;
}

/// The title bar's title: an optional parent [crumb], then the title at
/// 14/600 (`00` §5). No subtitle and no descriptor, ever. The title takes
/// `textTertiary` while the window is inactive.
class TitleBarTitle extends ConsumerWidget {
  const TitleBarTitle({super.key, required this.title, this.crumb});

  final String title;
  final TitleBarCrumb? crumb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final focused = ref.watch(windowStatusProvider.select((s) => s.focused));
    return Row(
      children: [
        if (crumb case final crumb?) ...[
          _CrumbLink(crumb: crumb),
          const SizedBox(width: AppSpacing.xsPlus),
        ],
        Flexible(
          child: Text(
            title,
            key: const Key('titleBarTitle'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: focused
                ? textTheme.titleMedium
                : textTheme.titleMedium?.copyWith(
                    color: context.colors.textTertiary,
                  ),
          ),
        ),
      ],
    );
  }
}

class _CrumbLink extends StatefulWidget {
  const _CrumbLink({required this.crumb});

  final TitleBarCrumb crumb;

  @override
  State<_CrumbLink> createState() => _CrumbLinkState();
}

class _CrumbLinkState extends State<_CrumbLink> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: colors.textTertiary);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (value) => setState(() => _hovered = value),
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.crumb.onTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: widget.crumb.onTap,
            child: FocusRing(
              focused: _focused,
              radius: AppRadii.item,
              child: Semantics(
                link: true,
                child: Text(
                  widget.crumb.label,
                  key: const Key('titleBarCrumb'),
                  style: style?.copyWith(
                    decoration: _hovered ? TextDecoration.underline : null,
                    decorationColor: colors.textTertiary,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xsPlus),
        ExcludeSemantics(child: Text('/', style: style)),
      ],
    );
  }
}
