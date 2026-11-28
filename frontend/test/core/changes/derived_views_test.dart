import 'package:bastide/core/changes/data_change.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:bastide/features/dashboard/application/dashboard_habits_provider.dart';
import 'package:bastide/features/dashboard/data/dashboard_repository.dart';
import 'package:bastide/features/dashboard/domain/dashboard_habits.dart';
import 'package:bastide/features/dashboard/domain/dashboard_summary.dart';
import 'package:bastide/features/dashboard/domain/dashboard_trends.dart';
import 'package:bastide/features/networth/application/networth_controller.dart';
import 'package:bastide/features/networth/data/networth_repository.dart';
import 'package:bastide/features/networth/domain/networth_summary.dart';
import 'package:bastide/features/transactions/application/review_count_provider.dart';
import 'package:bastide/features/transactions/application/transactions_controller.dart';
import 'package:bastide/features/transactions/data/transactions_repository.dart';
import 'package:bastide/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../support/dashboard_fixtures.dart';
import '../../support/networth_fixtures.dart';

/// Counts every read the views below make, by endpoint.
final _reads = <String, int>{};

void _count(String read) =>
    _reads.update(read, (n) => n + 1, ifAbsent: () => 1);

class _Dashboard extends Fake implements DashboardRepository {
  @override
  Future<DateTime?> latestMonthWithData() async {
    _count('latestMonth');
    return DateTime(2026, 5);
  }

  @override
  Future<DashboardSummary> summary(DateTime month) async {
    _count('summary $month');
    return specSummary();
  }

  @override
  Future<DashboardTrends> trends(
    DateTime month, {
    required DateTime currentMonth,
  }) async => specTrends();

  @override
  Future<DashboardHabits> habits(
    DateTime month, {
    required DateTime today,
  }) async {
    _count('habits');
    return specHabits();
  }
}

class _Networth extends Fake implements NetworthRepository {
  @override
  Future<NetWorthSummary> summary() async {
    _count('networth');
    return testNetworthSummary();
  }
}

final _row = Transaction(
  id: 't1',
  accountId: 'acc-1',
  bookedDate: DateTime(2026, 5, 12),
  valueDate: null,
  amountMinor: -4250,
  currency: 'EUR',
  descriptionRaw: 'CB MARCHE DU PORT',
  descriptionClean: 'MARCHE DU PORT',
  memo: null,
  merchant: 'MARCHE DU PORT',
  category: null,
  categorizationSource: CategorizationSource.uncategorized,
  categorizationConfidence: null,
  needsReview: true,
  fitid: null,
  dedupHash: 'hash-1',
  recurringSeriesId: null,
  createdAt: DateTime.utc(2026, 5, 13),
  updatedAt: DateTime.utc(2026, 5, 13),
);

class _Transactions extends Fake implements TransactionsRepository {
  @override
  Future<TransactionsPage> list({
    String? accountId,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? categoryId,
    bool? needsReview,
    String? importBatchId,
    String? q,
    int page = 1,
    bool includeLinkedCards = false,
  }) async {
    _count(needsReview == true ? 'reviewCount' : 'transactions');
    return TransactionsPage(items: [_row], page: 1, pageSize: 50, total: 1);
  }

  @override
  Future<Transaction> update(
    String id, {
    String? categoryId,
    String? descriptionClean,
    String? merchant,
  }) async => _row.copyWith(needsReview: false);
}

/// Reports from a provider's `ref`, the way every writer does.
final _reporterProvider = Provider<void Function(DataChange)>(
  (ref) => ref.reportChange,
);

void main() {
  late ProviderContainer container;

  setUp(() async {
    _reads.clear();
    container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(_Dashboard()),
        networthRepositoryProvider.overrideWithValue(_Networth()),
        transactionsRepositoryProvider.overrideWithValue(_Transactions()),
        dashboardTodayProvider.overrideWithValue(() => DateTime(2026, 5, 20)),
      ],
    );
    addTearDown(container.dispose);
    // On screen, as the panels showing them would hold them.
    for (final provider in <ProviderListenable<Object?>>[
      dashboardControllerProvider,
      dashboardHabitsProvider,
      reviewCountProvider,
      networthControllerProvider,
      transactionsControllerProvider,
    ]) {
      container.listen(provider, (_, _) {});
    }
    await _settle(container);
    _reads.clear();
  });

  Future<void> report(DataChange change) async {
    container.read(_reporterProvider)(change);
    await _settle(container);
  }

  test('relabelled rows re-read the dashboard, its habits and the review '
      'count, on the month shown, but not the net worth', () async {
    await container
        .read(dashboardControllerProvider.notifier)
        .changeMonth(DateTime(2026, 3));
    await _settle(container);
    _reads.clear();

    await report(DataChange.labels);

    expect(_reads, {
      'summary ${DateTime(2026, 3)}': 1,
      'habits': 1,
      'reviewCount': 1,
      'transactions': 1,
    });
  });

  test('a category picked by hand re-reads the dashboard (#406)', () async {
    await container
        .read(transactionsControllerProvider.notifier)
        .updateCategory(_row, 'groceries');
    await _settle(container);

    expect(_reads['summary ${DateTime(2026, 5)}'], 1);
    expect(_reads['habits'], 1);
    expect(_reads['reviewCount'], 1);
    // The page already holds the patched row: no reload under the user.
    expect(_reads['transactions'], isNull);
    expect(_reads['networth'], isNull);
  });

  test(
    'new ledger rows re-read every view of the rows and the balances',
    () async {
      await report(DataChange.ledger);

      expect(_reads['latestMonth'], 1);
      expect(_reads['habits'], 1);
      expect(_reads['reviewCount'], 1);
      expect(_reads['transactions'], 1);
      expect(_reads['networth'], 1);
    },
  );

  test('balances re-read the net worth alone', () async {
    await report(DataChange.balances);

    expect(_reads, {'networth': 1});
  });

  test('a preference re-reads the dashboard alone', () async {
    await report(DataChange.preferences);

    expect(_reads, {'summary ${DateTime(2026, 5)}': 1, 'habits': 1});
  });

  test('a replaced profile re-reads everything', () async {
    await report(DataChange.profile);

    expect(_reads['latestMonth'], 1);
    expect(_reads['habits'], 1);
    expect(_reads['reviewCount'], 1);
    expect(_reads['transactions'], 1);
    expect(_reads['networth'], 1);
  });
}

/// Lets every re-fetch a report started land.
Future<void> _settle(ProviderContainer container) async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
