import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockApiClient extends Mock implements ApiClient {}

/// A `/dashboard/month` answer. The backend picks the month when none is asked for, computes
/// the average and marks the month in progress; the controller only maps what it sends.
Map<String, dynamic> _monthJson({
  String month = '2026-05',
  bool hasData = true,
  int savingsRateGoalPercent = 20,
}) => {
  'month': month,
  'has_data': hasData,
  'in_progress': true,
  'days_elapsed': 20,
  'summary': {
    'income_minor': 285000,
    'expense_minor': 221435,
    'net_minor': 63565,
    'savings_rate': 0.223,
    'income_delta_pct': 2.1,
    'expense_delta_pct': 4.8,
    'net_delta_pct': -6.1,
    'savings_rate_delta_pct': 1.9,
    'savings_rate_goal_percent': savingsRateGoalPercent,
    'by_category': [
      {
        'category_id': 'garden',
        'name': 'Jardin',
        'hue': 'cat6',
        'amount_minor': 221435,
        'pct': 100.0,
      },
    ],
    'currency': 'EUR',
  },
  'savings': {
    'series': [
      {'month': '2026-04', 'saved_minor': 73710, 'in_progress': false},
      {'month': '2026-05', 'saved_minor': -11840, 'in_progress': true},
    ],
    'average_minor': 30935,
  },
  'currency': 'EUR',
};

void main() {
  late MockApiClient apiClient;
  late ProviderContainer container;

  /// Answers every `/dashboard/month` call, echoing the month asked for (May without one).
  void stubMonth({bool hasData = true, int savingsRateGoalPercent = 20}) {
    when(
      () => apiClient.get('/dashboard/month', query: any(named: 'query')),
    ).thenAnswer((invocation) async {
      final query = invocation.namedArguments[#query] as Map<String, String>;
      return _monthJson(
        month: query['month'] ?? '2026-05',
        hasData: hasData,
        savingsRateGoalPercent: savingsRateGoalPercent,
      );
    });
  }

  setUpAll(() {
    registerFallbackValue(<String, String>{});
  });

  setUp(() {
    apiClient = MockApiClient();
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(apiClient)],
    );
    addTearDown(container.dispose);
  });

  test(
    'build lets the backend pick the month and maps the view in one request',
    () async {
      stubMonth();

      final state = await container.read(dashboardControllerProvider.future);

      expect(state.month, DateTime(2026, 5));
      expect(state.hasTransactions, isTrue);
      expect(state.summary.incomeMinor, 285000);
      expect(state.summary.byCategory.single.hue, 'cat6');
      expect(state.trends.savingsSeries.map((p) => p.savedMinor), [
        73710,
        -11840,
      ]);
      // The average and the month in progress come from the server as they are.
      expect(state.trends.averageSavedMinor, 30935);
      expect(state.trends.inProgress, {1});
      verify(
        () => apiClient.get('/dashboard/month', query: <String, String>{}),
      ).called(1);
      verifyNoMoreInteractions(apiClient);
    },
  );

  test('no transaction at all: hasTransactions is false', () async {
    stubMonth(hasData: false);

    final state = await container.read(dashboardControllerProvider.future);

    expect(state.hasTransactions, isFalse);
  });

  test('changeMonth asks for the new month', () async {
    stubMonth();
    await container.read(dashboardControllerProvider.future);

    await container
        .read(dashboardControllerProvider.notifier)
        .changeMonth(DateTime(2026, 4));

    expect(
      container.read(dashboardControllerProvider).value!.month,
      DateTime(2026, 4),
    );
    verify(
      () => apiClient.get('/dashboard/month', query: {'month': '2026-04'}),
    ).called(1);
  });

  test('reloadSummary re-reads the shown month and its goal', () async {
    stubMonth();
    final controller = container.read(dashboardControllerProvider.notifier);
    await container.read(dashboardControllerProvider.future);
    await controller.changeMonth(DateTime(2026, 2));

    stubMonth(savingsRateGoalPercent: 35);
    await controller.reloadSummary();

    final state = container.read(dashboardControllerProvider).value!;
    // The month the user paged to stays; only the goal moved.
    expect(state.month, DateTime(2026, 2));
    expect(state.summary.savingsRateGoal, closeTo(0.35, 1e-9));
  });

  test('refresh re-reads the selected month, data flag included', () async {
    stubMonth(hasData: false);
    await container.read(dashboardControllerProvider.future);

    stubMonth();
    await container.read(dashboardControllerProvider.notifier).refresh();

    expect(
      container.read(dashboardControllerProvider).value!.hasTransactions,
      isTrue,
    );
    verify(
      () => apiClient.get('/dashboard/month', query: {'month': '2026-05'}),
    ).called(1);
  });

  test('a failed month change surfaces as an AsyncError', () async {
    stubMonth();
    await container.read(dashboardControllerProvider.future);

    when(
      () => apiClient.get('/dashboard/month', query: any(named: 'query')),
    ).thenThrow(
      const ApiFailure(code: 'DASHBOARD_MONTH_INVALID', message: 'bad month'),
    );
    await container
        .read(dashboardControllerProvider.notifier)
        .changeMonth(DateTime(2026, 13));

    final state = container.read(dashboardControllerProvider);
    expect(state.hasError, isTrue);
    expect((state.error as ApiFailure).code, 'DASHBOARD_MONTH_INVALID');
  });
}
