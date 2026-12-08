import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/settings/presentation/ai_settings_group.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/review_queue.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/desktop_surface.dart';
import '../../support/accounts_api.dart';
import '../../support/transactions_api.dart';
import '../../support/pump_panel.dart';

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'BNP Paribas',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

const _catalog = [
  AppCategory(
    id: 'c-electronics',
    userId: null,
    parentId: null,
    name: 'category.shopping.electronics',
    kind: 'expense',
    icon: 'devices',
    color: 'cat0',
    isSystem: true,
  ),
];

const _electronics = TransactionCategory(
  id: 'c-electronics',
  name: 'category.shopping.electronics',
  kind: 'expense',
  icon: 'devices',
  color: 'cat0',
);

final _row = Transaction(
  id: 't-proposed',
  accountId: 'a1',
  bookedDate: DateTime(2026, 5, 12),
  valueDate: null,
  amountMinor: -4990,
  currency: 'EUR',
  descriptionRaw: 'CB NOVATECH SAS 12/05',
  descriptionClean: 'Novatech',
  memo: null,
  merchant: 'Novatech',
  category: _electronics,
  categorizationSource: CategorizationSource.model,
  categorizationConfidence: 0.71,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-proposed',
  createdAt: DateTime.utc(2026, 5, 12),
  updatedAt: DateTime.utc(2026, 5, 12),
);

Map<String, dynamic> _settingsJson({required bool aiEnabled}) => {
  'ai_enabled': aiEnabled,
  'inference_base_url': 'http://127.0.0.1:11434/v1',
  'model_tag': 'gemma3n:e4b',
  'confidence_threshold': 0.8,
  'savings_rate_goal_percent': 20,
};

/// Turning the toggle off has to return the `07` review
/// queue to its rules-only rendering with the calm invitation — not merely persist
/// a boolean. Both live in one tree here, sharing the real availability
/// provider, because that is the only way the wiring between them is actually
/// exercised.
void main() {
  testWidgets(
    'turning AI off returns the review queue to its rules-only rendering',
    (tester) async {
      useDesktopSurface(tester);
      tester.view.physicalSize = const Size(1440, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // The sidecar's copy, so a later GET reports what the PATCH stored — which
      // is exactly what the availability lookup behind the queue re-reads.
      var aiEnabled = true;

      final api = FakeApi();
      api.on('GET', '/settings', (_) => _settingsJson(aiEnabled: aiEnabled));
      api.reply('GET', '/settings/inference/health', {
        'reachable': true,
        'models': ['gemma3n:e4b'],
        'detail': null,
      });
      api.reply('GET', '/transactions', transactionsPageJson([_row]));
      api.reply('GET', '/categories', [
        for (final c in _catalog) categoryJson(c),
      ]);
      api.reply('GET', '/accounts', [accountJson(_account)]);
      api.on('PATCH', '/settings', (call) {
        aiEnabled = call.json['ai_enabled'] as bool? ?? aiEnabled;
        return _settingsJson(aiEnabled: aiEnabled);
      });

      await tester.pumpWidget(
        panelApp(
          const Scaffold(
            body: Column(
              children: [
                SizedBox(width: 900, child: AiSettingsGroup()),
                Expanded(child: ReviewQueue()),
              ],
            ),
          ),
          api: api,
          overrides: [
            transactionFiltersProvider.overrideWith(_ReviewFilters.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // AI on and answering: the queue offers its stage-2 rendering, so there is
      // nothing to invite the user to.
      expect(find.byKey(const Key('reviewAiInvitation')), findsNothing);

      await tester.tap(find.byKey(const Key('settingsAiToggle')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reviewAiInvitation')), findsOneWidget);
      expect(find.byKey(const Key('reviewAiInvitationLink')), findsOneWidget);
    },
  );
}

/// The « À vérifier » tab, where the queue lives.
class _ReviewFilters extends TransactionFiltersNotifier {
  @override
  TransactionFilters build() => const TransactionFilters(needsReview: true);
}
