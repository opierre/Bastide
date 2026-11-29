import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/presentation/subscriptions_screen.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';
import '../../support/recurring_api.dart';
import '../../support/recurring_fixtures.dart';

/// « Fusionner » end to end through the real controller and repository, with
/// only the API faked: the click, the write, the reload and the feedback the
/// user sees for each outcome (issue #74).
void main() {
  final pair = MergeSuggestion(
    target: testSeries(id: 's2', label: 'STREAMCO - STREAMCO TV'),
    source: testSeries(label: 'STREAMCO'),
  );

  RecurringApi backend() => RecurringApi(
    FakeApi(),
    series: [pair.source, pair.target],
    summary: testSummary(),
    mergeSuggestions: [pair],
  );

  Future<void> pumpPanel(WidgetTester tester, RecurringApi backend) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(backend.api)],
        child: MaterialApp(
          locale: const Locale('fr'),
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SubscriptionsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a merge folds the pair into one row and says so', (
    tester,
  ) async {
    final api = backend();
    await pumpPanel(tester, api);
    expect(find.text('STREAMCO'), findsWidgets);

    await tester.tap(find.byKey(const Key('subscriptionsMergeAction')));
    await tester.pumpAndSettle();

    expect(api.merged.single.$1, 's2');
    expect(api.merged.single.$2, {'source_id': 's1'});
    expect(find.byKey(const Key('subscriptionsMergeBanner')), findsNothing);
    expect(find.byKey(const Key('seriesAmount-s1')), findsNothing);
    expect(find.byKey(const Key('seriesAmount-s2')), findsOneWidget);
    expect(find.text('Abonnements fusionnés'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('a merge that cannot reach the server is reported, not frozen', (
    tester,
  ) async {
    final api = backend();
    api.api.fail('POST', '/recurring/:id/merge');
    await pumpPanel(tester, api);

    await tester.tap(find.byKey(const Key('subscriptionsMergeAction')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('subscriptionsActionError')), findsOneWidget);
    expect(find.byKey(const Key('subscriptionsMergeBanner')), findsOneWidget);
    expect(find.text('Abonnements fusionnés'), findsNothing);
    // The button is released, so the user can try again.
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
