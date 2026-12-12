import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../l10n/app_localizations.dart';
import '../../navigation/sidebar_controller.dart';
import '../../router/routes.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../window/window_providers.dart';
import '../app_menu.dart';
import '../app_popover.dart';
import '../app_tooltip.dart';
import '../avatar_choice.dart';
import '../brand_mark.dart';
import '../focus_ring.dart';
import '../tomettes.dart';
import '../user_avatar.dart';
import '../window_controls.dart';

part 'crumbs.dart';
part 'sidebar.dart';
part 'title_bar.dart';
part 'user_row.dart';

class NavDestinationSpec {
  const NavDestinationSpec({
    required this.path,
    required this.icon,
    required this.label,
  });

  final String path;

  /// A Fluent glyph (regular style, 16 px drawing). Selection is carried by
  /// the item's ground and weight, never by a filled variant (`00` §5).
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
          icon: FluentIcons.board_16_regular,
          label: l10n.navDashboard,
        ),
        NavDestinationSpec(
          path: AppRoutes.accounts,
          icon: FluentIcons.wallet_16_regular,
          label: l10n.navAccounts,
        ),
        NavDestinationSpec(
          path: AppRoutes.transactions,
          icon: FluentIcons.arrow_swap_16_regular,
          label: l10n.navTransactions,
        ),
      ],
    ),
    NavSectionSpec(
      label: l10n.navSectionManage,
      destinations: [
        NavDestinationSpec(
          path: AppRoutes.imports,
          icon: FluentIcons.arrow_download_16_regular,
          label: l10n.navImports,
        ),
        NavDestinationSpec(
          path: AppRoutes.categories,
          icon: FluentIcons.tag_multiple_16_regular,
          label: l10n.navCategories,
        ),
        NavDestinationSpec(
          path: AppRoutes.subscriptions,
          icon: FluentIcons.arrow_repeat_all_16_regular,
          label: l10n.navSubscriptions,
        ),
        NavDestinationSpec(
          path: AppRoutes.goals,
          icon: FluentIcons.flag_16_regular,
          label: l10n.navGoals,
        ),
      ],
    ),
    NavSectionSpec(
      label: l10n.navSectionWealth,
      destinations: [
        NavDestinationSpec(
          path: AppRoutes.mortgages,
          icon: FluentIcons.home_16_regular,
          label: l10n.navMortgages,
        ),
        NavDestinationSpec(
          path: AppRoutes.investments,
          icon: FluentIcons.data_trending_16_regular,
          label: l10n.navPlacements,
        ),
        NavDestinationSpec(
          path: AppRoutes.simulations,
          icon: FluentIcons.calculator_16_regular,
          label: l10n.navSimulator,
        ),
        NavDestinationSpec(
          path: AppRoutes.networth,
          icon: FluentIcons.data_pie_16_regular,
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
        icon: FluentIcons.settings_16_regular,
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
