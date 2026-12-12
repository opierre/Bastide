import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_menu.dart';
import '../../../core/widgets/app_popover.dart';
import '../../../core/widgets/status_text.dart';
import '../../../l10n/app_localizations.dart';
import '../application/linked_cards.dart';
import '../domain/account.dart';
import 'settlement_rule_dialog.dart';

/// The status after an account's name in the accounts table
/// (`docs/design/05-accounts.md` §Section): `credit-card` and « 1 carte »,
/// opening the linked-cards menu. Each card keeps its own actions there; the
/// account's own edit and archive live in its detail's title bar. Renders
/// nothing when no card is settled on the account.
class LinkedCardsButton extends ConsumerWidget {
  const LinkedCardsButton({
    super.key,
    required this.account,
    required this.onEditCard,
    required this.onArchiveCard,
  });

  final Account account;
  final ValueChanged<Account> onEditCard;
  final ValueChanged<Account> onArchiveCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final cards = ref.watch(linkedCardsProvider(account.id));
    if (cards.isEmpty) return const SizedBox.shrink();
    final label = l10n.accountsCardCount(cards.length);

    return AppMenuAnchor(
      alignmentOffset: const Offset(0, AppSpacing.xs),
      menuChildren: [
        for (final card in cards)
          AppSubmenuItem(
            key: Key('linkedCard-${card.id}'),
            label: card.name,
            leading: const Icon(FluentIcons.payment_16_regular),
            menuChildren: [
              _CardAction(
                key: Key('linkedCardEdit-${card.id}'),
                icon: FluentIcons.edit_16_regular,
                label: l10n.accountEdit,
                onPressed: () => onEditCard(card),
              ),
              if (card.type == AccountType.deferredCard)
                _CardAction(
                  key: Key('linkedCardSettlementRule-${card.id}'),
                  icon: FluentIcons.task_list_square_ltr_16_regular,
                  label: l10n.accountSettlementRule,
                  onPressed: () => showSettlementRuleDialog(context, card),
                ),
              // Archive, never delete: a card's transactions are history.
              _CardAction(
                key: Key('linkedCardArchive-${card.id}'),
                icon: FluentIcons.archive_16_regular,
                label: l10n.accountArchive,
                onPressed: () => onArchiveCard(card),
              ),
            ],
          ),
      ],
      builder: (context, controller, _) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: Key('accountLinkedCards-${account.id}'),
            behavior: HitTestBehavior.opaque,
            // The row under it opens the account; this opens the cards only.
            onTap: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: StatusText(
              label: label,
              icon: FluentIcons.payment_16_regular,
            ),
          ),
        ),
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AppMenuItem(label: label, leading: Icon(icon), onPressed: onPressed);
  }
}
