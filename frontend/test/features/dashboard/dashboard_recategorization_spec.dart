import 'dart:async';

import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/features/accounts/domain/account.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import 'package:bastide/features/dashboard/domain/dashboard_summary.dart';
import 'package:bastide/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:bastide/features/transactions/presentation/transactions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/accounts_api.dart';
import '../../support/dashboard_api.dart';
import '../../support/dashboard_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/settings_api.dart';
import '../../support/transactions_api.dart';

// Every name, amount and date below is invented.

final _may = DateTime(2026, 5);

const _transportRef = TransactionCategory(
  id: 'c4',
  name: 'category.transport',
  kind: 'expense',
  icon: 'car',
  color: 'cat3',
);

const _catalog = [
  AppCategory(
    id: 'c2',
    userId: null,
    parentId: null,
    name: 'category.food',
    kind: 'expense',
    icon: 'cart',
    color: 'cat2',
    isSystem: true,
  ),
  AppCategory(
    id: 'c4',
    userId: null,
    parentId: null,
    name: 'category.transport',
    kind: 'expense',
    icon: 'car',
    color: 'cat3',
    isSystem: true,
  ),
];

final _account = Account(
  id: 'a1',
  name: 'Compte courant',
  type: AccountType.checking,
  institution: 'Banque Exemple',
  currency: 'EUR',
  openingBalanceMinor: 0,
  balanceMinor: 0,
  archived: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// A 45,00 € expense filed under transport, which the user moves to food.
final _bakery = Transaction(
  id: 't1',
  accountId: 'a1',
  bookedDate: DateTime(2026, 5, 12),
  valueDate: null,
  amountMinor: -4500,
  currency: 'EUR',
  descriptionRaw: 'CB BOULANGERIE EXEMPLE',
  descriptionClean: 'BOULANGERIE EXEMPLE',
  memo: null,
  merchant: 'Boulangerie Exemple',
  category: _transportRef,
  categorizationSource: CategorizationSource.rule,
  categorizationConfidence: null,
  needsReview: false,
  fitid: null,
  dedupHash: 'hash-t1',
  createdAt: DateTime.utc(2026, 5, 12),
  updatedAt: DateTime.utc(2026, 5, 12),
);

/// May with [foodMinor] spent on food and [transportMinor] on transport.
DashboardState _month({required int foodMinor, required int transportMinor}) {
  final total = foodMinor + transportMinor;
  double pct(int minor) => (minor * 1000 / total).round() / 10;
  return DashboardState(
    month: _may,
    summary: specSummary(
      expenseMinor: total,
      byCategory: [
        CategoryBreakdown(
          categoryId: 'c2',
          name: 'category.food',
          hue: 'cat2',
          amountMinor: foodMinor,
          pct: pct(foodMinor),
        ),
        CategoryBreakdown(
          categoryId: 'c4',
          name: 'category.transport',
          hue: 'cat3',
          amountMinor: transportMinor,
          pct: pct(transportMinor),
        ),
      ],
    ),
    trends: specTrends(),
    hasTransactions: true,
  );
}

/// May's habits with the same two amounts, against fixed averages.
DashboardHabits _habits({
  required int foodMinor,
  required int transportMinor,
}) => DashboardHabits(
  month: _may,
  monthsCounted: 12,
  daysElapsed: null,
  rows: [
    CategoryHabit(
      categoryId: 'c2',
      name: 'category.food',
      hue: 'cat2',
      amountMinor: foodMinor,
      averageMinor: 40000,
      gapMinor: foodMinor - 40000,
    ),
    CategoryHabit(
      categoryId: 'c4',
      name: 'category.transport',
      hue: 'cat3',
      amountMinor: transportMinor,
      averageMinor: 20000,
      gapMinor: transportMinor - 20000,
    ),
  ],
  totalGapMinor: foodMinor + transportMinor - 60000,
  currency: 'EUR',
);

String _money(int minor) =>
    formatAmount(amountMinor: minor, currency: 'EUR', locale: 'fr');

Finder _byKey(String key) => find.byKey(Key(key));

/// [minor] as shown in the dashboard element keyed [key].
Finder _amountIn(String key, int minor) =>
    find.descendant(of: _byKey(key), matching: find.text(_money(minor)));

void main() {
  testWidgets(
    'a category changed by hand moves the dashboard\'s breakdown and habits, '
    'without a loading state',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      final ledger = TransactionsApi(
        api,
        items: [_bakery],
        categories: _catalog,
      );
      AccountsApi(api, accounts: [_account]);
      serveSettings(api);
      serveDashboard(
        api,
        state: _month(foodMinor: 48000, transportMinor: 21000),
      );
      // The backend's figures follow the ledger: once the row is refiled,
      // its 45,00 € count under food. The refreshed reads wait on [answer],
      // so the test can look at the panel while they are in flight.
      final answer = Completer<void>();
      bool refiled() => ledger.patched.isNotEmpty;
      api.on('GET', '/dashboard/month', (_) async {
        if (!refiled()) {
          return dashboardStateJson(
            _month(foodMinor: 48000, transportMinor: 21000),
          );
        }
        await answer.future;
        return dashboardStateJson(
          _month(foodMinor: 52500, transportMinor: 16500),
        );
      });
      api.on('GET', '/dashboard/habits', (_) async {
        if (!refiled()) {
          return habitsJson(_habits(foodMinor: 48000, transportMinor: 21000));
        }
        await answer.future;
        return habitsJson(_habits(foodMinor: 52500, transportMinor: 16500));
      });

      final router = GoRouter(
        initialLocation: DashboardScreen.path,
        routes: [
          GoRoute(
            path: DashboardScreen.path,
            builder: (_, _) => const Scaffold(body: DashboardScreen()),
          ),
          GoRoute(
            path: TransactionsScreen.path,
            builder: (_, _) => const Scaffold(body: TransactionsScreen()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiClientProvider.overrideWithValue(api)],
          child: MaterialApp.router(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('fr'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_amountIn('dashboardSpendingRow-c4', 21000), findsOneWidget);
      expect(_amountIn('dashboardHabitRow-c4', 21000), findsOneWidget);

      // Transport's habits row opens Transactions on its operations; the
      // user files the bakery under food.
      await tester.tap(_byKey('dashboardHabitRow-c4'));
      await tester.pumpAndSettle();
      await tester.tap(_byKey('transactionRowCategory'));
      await tester.pumpAndSettle();
      await tester.tap(_byKey('categoryPickerItem-c2'));
      await tester.pumpAndSettle();
      expect(ledger.patched.single.$1, 't1');
      expect(ledger.patched.single.$2, {'category_id': 'c2'});

      // Back on the dashboard: May's figures stay on screen, no skeleton,
      // while the month and its habits are read again.
      router.go(DashboardScreen.path);
      await tester.pumpAndSettle();
      expect(_byKey('dashboardLoadingIndicator'), findsNothing);
      expect(_byKey('dashboardHabitsLoading'), findsNothing);
      expect(_amountIn('dashboardSpendingRow-c4', 21000), findsOneWidget);
      expect(_amountIn('dashboardHabitRow-c4', 21000), findsOneWidget);

      answer.complete();
      await tester.pumpAndSettle();

      expect(_amountIn('dashboardSpendingRow-c2', 52500), findsOneWidget);
      expect(_amountIn('dashboardSpendingRow-c4', 16500), findsOneWidget);
      expect(_amountIn('dashboardHabitRow-c2', 52500), findsOneWidget);
      expect(_amountIn('dashboardHabitRow-c4', 16500), findsOneWidget);
      // Still May: the refresh stays on the month on display.
      expect(
        api.callsTo('GET', '/dashboard/month').last.query?['month'],
        '2026-05',
      );
    },
  );
}
