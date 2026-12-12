part of 'app_shell.dart';

class _Sidebar extends ConsumerWidget {
  const _Sidebar({
    super.key,
    required this.sections,
    required this.settings,
    required this.currentPath,
    required this.onNavigate,
    required this.badges,
    required this.session,
  });

  final List<NavSectionSpec> sections;
  final NavDestinationSpec settings;
  final String currentPath;
  final ValueChanged<String> onNavigate;
  final Map<String, ProviderListenable<int>> badges;
  final ShellSession? session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final motion = MotionSpec.of(context);

    // The width travels over `move` and snaps under reduced motion (`00`
    // §13). The tween starts at its end, so the first paint draws the sidebar
    // where it is.
    return TweenAnimationBuilder<double>(
      tween: Tween(
        end: collapsed ? AppSizes.sidebarCollapsed : AppSizes.sidebar,
      ),
      duration: motion.duration(MotionKind.move),
      curve: motion.curve,
      builder: (context, width, _) => _content(
        context,
        ref,
        width: width,
        // The labels go at the start of a collapse and come back at the end
        // of an expansion, so no label is ever clipped mid-word: anything
        // narrower than the full sidebar is laid out as the icon rail.
        collapsed: collapsed || width < AppSizes.sidebar,
      ),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref, {
    required double width,
    required bool collapsed,
  }) {
    final systemButtons = ref.watch(systemWindowButtonsProvider);
    final colors = context.colors;

    Widget item(NavDestinationSpec destination) => _NavItem(
      key: Key('nav${destination.path}'),
      destination: destination,
      badge: badges[destination.path],
      selected: isWithinDestination(currentPath, destination.path),
      collapsed: collapsed,
      onTap: () => onNavigate(destination.path),
    );

    return Container(
      width: width,
      clipBehavior: Clip.hardEdge,
      // On macOS the brand row is the window's top 48 px band, beside the
      // system's buttons, so it starts at the very top.
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sm,
        systemButtons ? 0 : AppSpacing.smPlus,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.rail,
        border: Border(right: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BrandRow(collapsed: collapsed, systemButtons: systemButtons),
          Expanded(
            // The groups scroll only when the window is shorter than the
            // stack; otherwise the empty stretch takes what is left.
            child: CustomScrollView(
              slivers: [
                SliverList.list(
                  children: [
                    for (final section in sections) ...[
                      if (collapsed)
                        // The group labels become a gap: no width reads
                        // « Vue d'ensemble » usefully at 56 px.
                        const SizedBox(height: AppSpacing.sm)
                      else
                        _GroupLabel(section.label),
                      for (final destination in section.destinations)
                        item(destination),
                    ],
                  ],
                ),
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Tomettes(fade: TomettesFade.vertical),
                ),
              ],
            ),
          ),
          _CollapseToggle(collapsed: collapsed),
          item(settings),
          _SidebarFoot(collapsed: collapsed, session: session),
        ],
      ),
    );
  }
}

/// The brand row, which also moves the window (`00` §5).
///
/// On macOS it shares the window's top 48 px band with the system's three
/// buttons: the lockup starts 14 px after them, and the collapsed rail, which
/// the buttons overhang, hides the mark.
class _BrandRow extends StatelessWidget {
  const _BrandRow({required this.collapsed, required this.systemButtons});

  final bool collapsed;
  final bool systemButtons;

  /// Where the lockup starts on macOS, inside the sidebar's 8 px padding.
  static const _macLockupStart =
      AppSizes.macWindowButtonsInset +
      AppSizes.macWindowButtons +
      AppSizes.macBrandAfterButtons -
      AppSpacing.sm;

  @override
  Widget build(BuildContext context) {
    if (systemButtons) {
      return WindowDragArea(
        key: const Key('brandRowDragArea'),
        child: SizedBox(
          height: AppSizes.titleBar,
          child: collapsed
              ? null
              : const Padding(
                  padding: EdgeInsetsDirectional.only(start: _macLockupStart),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: BrandLockup(),
                  ),
                ),
        ),
      );
    }
    return WindowDragArea(
      key: const Key('brandRowDragArea'),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          collapsed ? 0 : AppSpacing.sm,
          AppSpacing.xs,
          collapsed ? 0 : AppSpacing.sm,
          AppSpacing.sidebarBrandBottom,
        ),
        child: collapsed
            ? const _RailSlot(child: BrandMark())
            : const Align(
                alignment: AlignmentDirectional.centerStart,
                child: BrandLockup(),
              ),
      ),
    );
  }
}

/// Where an icon sits on the icon rail: centred in the collapsed sidebar's
/// inner width, held at the start of whatever width the sidebar has. At rest
/// the two are the same; while the width travels, the icons keep their place
/// instead of drifting with the sidebar's centre.
class _RailSlot extends StatelessWidget {
  const _RailSlot({required this.child});

  /// The collapsed sidebar's width inside its 8 px padding, minus 2 px for
  /// its right hairline rather than 1: an even width centres the even-sized
  /// icons and mark on whole pixels, where 39 px put them on a half pixel and
  /// blurred them.
  static final _width =
      AppSizes.sidebarCollapsed -
      2 * AppSpacing.sm -
      2 * const BorderSide().width;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: _width,
        child: Center(child: child),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sidebarLabelTop,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.colors.textTertiary),
      ),
    );
  }
}

/// A 30 px sidebar row: the shape of a nav item, shared by the destinations
/// and the user row. Hover and focus change at once (`00` §13); the focus
/// outline follows the row's radius.
class _SidebarRow extends StatefulWidget {
  const _SidebarRow({
    required this.onTap,
    required this.selected,
    required this.collapsed,
    required this.tooltip,
    required this.builder,
    super.key,
    this.height = AppSizes.navItem,
    this.tooltipWhenExpanded = false,
  });

  final VoidCallback onTap;
  final bool selected;
  final bool collapsed;

  /// Shown on the collapsed sidebar, where the label is gone.
  final String tooltip;

  /// Also shows [tooltip] on the expanded sidebar, for a row whose label does
  /// not say everything (the collapse toggle names its shortcut there).
  final bool tooltipWhenExpanded;
  final double height;
  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<_SidebarRow> createState() => _SidebarRowState();
}

class _SidebarRowState extends State<_SidebarRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final highlighted = widget.selected || _hovered;

    Widget row = FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (value) => setState(() => _hovered = value),
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: FocusRing(
          focused: _focused,
          radius: AppRadii.control,
          child: Container(
            height: widget.height,
            padding: widget.collapsed
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            alignment: AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: highlighted ? colors.hover : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: widget.collapsed
                ? _RailSlot(child: widget.builder(context, _hovered))
                : widget.builder(context, _hovered),
          ),
        ),
      ),
    );

    row = Semantics(button: true, selected: widget.selected, child: row);
    return widget.collapsed || widget.tooltipWhenExpanded
        ? AppTooltip(message: widget.tooltip, child: row)
        : row;
  }
}

/// Collapses and expands the sidebar, just above « Paramètres »: the same
/// switch as `Ctrl+B`, so the two never disagree, and the choice is kept on
/// this device by [SidebarCollapsed].
class _CollapseToggle extends ConsumerWidget {
  const _CollapseToggle({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;

    return _SidebarRow(
      key: const Key('sidebarCollapseToggle'),
      onTap: () => ref.read(sidebarCollapsedProvider.notifier).toggle(),
      selected: false,
      collapsed: collapsed,
      tooltip: collapsed
          ? l10n.sidebarExpandTooltip
          : l10n.sidebarCollapseTooltip,
      tooltipWhenExpanded: true,
      builder: (context, hovered) {
        final foreground = hovered ? colors.text : colors.textSecondary;
        final icon = Icon(
          collapsed
              ? LucideIcons400.panelLeftOpen
              : LucideIcons400.panelLeftClose,
          size: collapsed ? AppSizes.iconLarge : AppSizes.icon,
          color: foreground,
        );
        if (collapsed) return icon;
        return Row(
          children: [
            icon,
            const SizedBox(width: AppSpacing.navIconGap),
            Expanded(
              child: Text(
                l10n.sidebarCollapse,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NavItem extends ConsumerWidget {
  const _NavItem({
    super.key,
    required this.destination,
    required this.badge,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final NavDestinationSpec destination;
  final ProviderListenable<int>? badge;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final badge = this.badge;
    final reviewCount = badge == null ? 0 : ref.watch(badge);

    return _SidebarRow(
      onTap: onTap,
      selected: selected,
      collapsed: collapsed,
      tooltip: destination.label,
      builder: (context, hovered) {
        final foreground = selected || hovered
            ? colors.text
            : colors.textSecondary;
        final icon = Icon(
          destination.icon,
          size: collapsed ? AppSizes.iconLarge : AppSizes.icon,
          color: foreground,
        );
        if (collapsed) return icon;
        return Row(
          children: [
            icon,
            const SizedBox(width: AppSpacing.navIconGap),
            Expanded(
              child: Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (selected ? textTheme.labelLarge : textTheme.bodyMedium)
                    ?.copyWith(color: foreground),
              ),
            ),
            // Hidden at zero: an empty queue is not news.
            if (reviewCount > 0)
              Text(
                '$reviewCount',
                key: const Key('sidebarReviewCount'),
                semanticsLabel: l10n.sidebarReviewCount(reviewCount),
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        );
      },
    );
  }
}
