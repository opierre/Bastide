part of 'app_shell.dart';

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
          leading: const Icon(FluentIcons.door_arrow_right_16_regular),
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
                FluentIcons.chevron_up_down_16_regular,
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
      FluentIcons.lock_closed_16_regular,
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
