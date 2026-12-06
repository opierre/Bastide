import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../l10n/app_localizations.dart';
import '../navigation/sidebar_controller.dart';
import '../router/routes.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../window/window_providers.dart';
import 'app_menu.dart';
import 'app_popover.dart';
import 'app_tooltip.dart';
import 'avatar_choice.dart';
import 'brand_mark.dart';
import 'focus_ring.dart';
import 'tomettes.dart';
import 'user_avatar.dart';
import 'window_controls.dart';

class NavDestinationSpec {
  const NavDestinationSpec({
    required this.path,
    required this.icon,
    required this.label,
  });

  final String path;

  /// A Lucide glyph. Selection is carried by the item's ground and weight,
  /// never by a filled variant (`00` §5).
  final IconData icon;
  final String label;
}

/// The signed-in user as the sidebar's user row shows them.
@immutable
class ShellUser {
  const ShellUser({required this.name, required this.avatar, this.picture});

  final String name;
  final AvatarChoice avatar;

  /// The uploaded picture's bytes, when [avatar] is one and they are loaded.
  final Uint8List? picture;

  @override
  bool operator ==(Object other) =>
      other is ShellUser &&
      other.name == name &&
      other.avatar == avatar &&
      other.picture == picture;

  @override
  int get hashCode => Object.hash(name, avatar, picture);
}

/// Who the sidebar's foot shows, and how its menu signs them out. The router
/// injects it, so the shell never reaches into the auth feature.
@immutable
class ShellSession {
  const ShellSession({required this.user, required this.signOut});

  /// The signed-in user; `null` hides the user row.
  final ProviderListenable<ShellUser?> user;

  /// Ends the session; the router's auth redirect then shows the login screen.
  final VoidCallback signOut;
}

class NavSectionSpec {
  const NavSectionSpec({required this.label, required this.destinations});

  final String label;
  final List<NavDestinationSpec> destinations;
}

/// Right-aligned controls a panel contributes to the title bar — a month
/// selector, a search field, a primary action.
///
/// The shell resolves these from the current route rather than letting a screen
/// push into the bar during build: the title bar sits *above* the content in
/// the tree, so a child cannot fill a parent's slot in the same frame. Each
/// panel's controls are their own widget and watch whatever providers they
/// need.
typedef TopBarActionsBuilder = List<Widget> Function(BuildContext context);

/// The title-bar title of a panel that names something more specific than its
/// section — an account's detail names the account, with a crumb back to the
/// list. Resolved from the route, like [TopBarActionsBuilder]; it returns a
/// [TitleBarTitle]. Panels without one show their section's label.
typedef TopBarTitleBuilder = Widget Function(BuildContext context);

/// Whether [path] is [destinationPath] or a page beneath it: an account's
/// detail (`/accounts/<id>`) keeps « Comptes » selected, since it is a view
/// *within* that section rather than a section of its own.
bool isWithinDestination(String path, String destinationPath) =>
    path == destinationPath || path.startsWith('$destinationPath/');

/// The fixed sidebar and title bar (`docs/design/00-design-system.md` §5).
///
/// Position and behaviour of the chrome are identical on every panel: feature
/// screens render only into [child] and reach the bar through
/// [actionsBuilder] and [titleBuilder]. `Ctrl+B` collapses and expands the
/// sidebar from anywhere in the window.
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.currentPath,
    required this.onNavigate,
    required this.child,
    this.actionsBuilder,
    this.titleBuilder,
    this.badges = const {},
    this.session,
  });

  final String currentPath;
  final ValueChanged<String> onNavigate;
  final Widget child;

  /// Contextual controls for the current panel, at the title bar's right.
  final TopBarActionsBuilder? actionsBuilder;

  /// Replaces the section's label in the title bar.
  final TopBarTitleBuilder? titleBuilder;

  /// The count each destination shows at its right edge, by destination
  /// path. The router injects them, as it does [actionsBuilder], so the shell
  /// never reaches into the feature that owns a count.
  final Map<String, ProviderListenable<int>> badges;

  /// The user row in the sidebar's foot; none without a session.
  final ShellSession? session;

  static List<NavSectionSpec> sections(AppLocalizations l10n) => [
    NavSectionSpec(
      label: l10n.navSectionOverview,
      destinations: [
        NavDestinationSpec(
          path: AppRoutes.dashboard,
          icon: LucideIcons300.layoutDashboard,
          label: l10n.navDashboard,
        ),
        NavDestinationSpec(
          path: AppRoutes.accounts,
          icon: LucideIcons300.wallet,
          label: l10n.navAccounts,
        ),
        NavDestinationSpec(
          path: AppRoutes.transactions,
          icon: LucideIcons300.arrowLeftRight,
          label: l10n.navTransactions,
        ),
      ],
    ),
    NavSectionSpec(
      label: l10n.navSectionManage,
      destinations: [
        NavDestinationSpec(
          path: AppRoutes.imports,
          icon: LucideIcons300.download,
          label: l10n.navImports,
        ),
        NavDestinationSpec(
          path: AppRoutes.categories,
          icon: LucideIcons300.tags,
          label: l10n.navCategories,
        ),
        NavDestinationSpec(
          path: AppRoutes.subscriptions,
          icon: LucideIcons300.repeat,
          label: l10n.navSubscriptions,
        ),
        NavDestinationSpec(
          path: AppRoutes.goals,
          icon: LucideIcons300.flag,
          label: l10n.navGoals,
        ),
      ],
    ),
    NavSectionSpec(
      label: l10n.navSectionWealth,
      destinations: [
        NavDestinationSpec(
          path: AppRoutes.mortgages,
          icon: LucideIcons300.house,
          label: l10n.navMortgages,
        ),
        NavDestinationSpec(
          path: AppRoutes.investments,
          icon: LucideIcons300.chartLine,
          label: l10n.navPlacements,
        ),
        NavDestinationSpec(
          path: AppRoutes.simulations,
          icon: LucideIcons300.calculator,
          label: l10n.navSimulator,
        ),
        NavDestinationSpec(
          path: AppRoutes.networth,
          icon: LucideIcons300.chartPie,
          label: l10n.navNetworth,
        ),
      ],
    ),
  ];

  /// « Paramètres », below the sidebar's empty stretch so the primary items
  /// keep their vertical position as the app grows.
  static NavDestinationSpec settings(AppLocalizations l10n) =>
      NavDestinationSpec(
        path: AppRoutes.settings,
        icon: LucideIcons300.settings,
        label: l10n.navSettings,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final navSections = sections(l10n);
    final active = [
      ...navSections.expand((section) => section.destinations),
      settings(l10n),
    ].where((d) => isWithinDestination(currentPath, d.path)).firstOrNull;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            ref.read(sidebarCollapsedProvider.notifier).toggle(),
      },
      // Holds the window's focus when no control has it, so the shortcut
      // works before anything was clicked.
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: context.colors.bg,
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Sidebar(
                key: const Key('appNavRail'),
                sections: navSections,
                settings: settings(l10n),
                currentPath: currentPath,
                onNavigate: onNavigate,
                badges: badges,
                session: session,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TitleBar(
                      key: const Key('appTopBar'),
                      title:
                          titleBuilder?.call(context) ??
                          TitleBarTitle(title: active?.label ?? ''),
                      actions: actionsBuilder?.call(context) ?? const [],
                    ),
                    Expanded(child: child),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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

  /// The collapsed sidebar's width inside its 8 px padding and its right
  /// hairline.
  static final _width =
      AppSizes.sidebarCollapsed - 2 * AppSpacing.sm - const BorderSide().width;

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
              ? LucideIcons300.panelLeftOpen
              : LucideIcons300.panelLeftClose,
          size: AppSizes.icon,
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
          size: AppSizes.icon,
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

/// The sidebar foot, above a hairline: the user row that opens the user menu,
/// then the privacy line (`00` §5).
class _SidebarFoot extends StatelessWidget {
  const _SidebarFoot({required this.collapsed, required this.session});

  final bool collapsed;
  final ShellSession? session;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (session case final session?)
            _UserRow(collapsed: collapsed, session: session),
          _PrivacyLine(collapsed: collapsed),
        ],
      ),
    );
  }
}

/// The user row and its menu. Paramètres is not in it: the sidebar already
/// has its own item.
class _UserRow extends ConsumerStatefulWidget {
  const _UserRow({required this.collapsed, required this.session});

  final bool collapsed;
  final ShellSession session;

  @override
  ConsumerState<_UserRow> createState() => _UserRowState();
}

class _UserRowState extends ConsumerState<_UserRow> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(widget.session.user);
    if (user == null) return const SizedBox.shrink();

    final colors = context.colors;
    final avatar = UserAvatar(
      name: user.name,
      avatar: user.avatar,
      image: user.picture,
      size: AppSizes.avatarSmall,
    );

    return AppMenuAnchor(
      controller: _menu,
      menuChildren: [
        AppMenuItem(
          key: const Key('userMenuLogoutItem'),
          label: l10n.userMenuLogout,
          leading: const Icon(LucideIcons300.logOut),
          onPressed: widget.session.signOut,
        ),
      ],
      child: _SidebarRow(
        key: const Key('userMenuButton'),
        onTap: () => _menu.isOpen ? _menu.close() : _menu.open(),
        selected: false,
        collapsed: widget.collapsed,
        tooltip: user.name,
        height: AppSizes.navItem + AppSpacing.xs,
        builder: (context, hovered) {
          if (widget.collapsed) return avatar;
          return Row(
            children: [
              avatar,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: colors.text),
                ),
              ),
              Icon(
                LucideIcons300.chevronsUpDown,
                size: AppSizes.iconSmall,
                color: colors.textTertiary,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The always-visible promise about where the data lives. It sits in the
/// sidebar foot, under the user whose data it describes.
class _PrivacyLine extends StatelessWidget {
  const _PrivacyLine({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final lock = Icon(
      LucideIcons300.lock,
      size: AppSizes.iconSmall,
      color: colors.textTertiary,
    );

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: collapsed ? 0 : AppSpacing.sm,
        vertical: AppSpacing.xsPlus,
      ),
      child: collapsed
          ? AppTooltip(
              message: l10n.sidebarPrivacyBadge,
              child: _RailSlot(child: lock),
            )
          : Row(
              children: [
                lock,
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    l10n.sidebarPrivacyBadge,
                    key: const Key('sidebarPrivacyBadge'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                  ),
                ),
              ],
            ),
    );
  }
}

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
