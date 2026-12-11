import 'package:bastide/app.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/core/app_info.dart';
import 'package:bastide/core/backend/backend_providers.dart';
import 'package:bastide/core/backend/backend_supervisor.dart';
import 'package:bastide/features/auth/application/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_api.dart';
import '../../support/fake_process.dart';

/// The real [BackendController] over a supervisor whose processes are fakes:
/// each launch takes the next [FakeProcess] and a token of its own.
void main() {
  late List<FakeProcess> processes;
  late List<String> tokens;

  Future<void> pumpApp(WidgetTester tester) async {
    processes = [];
    tokens = [];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          externalBackendProvider.overrideWithValue(null),
          appVersionProvider.overrideWith((ref) async => '0.1.0'),
          backendSupervisorProvider.overrideWith((ref) {
            final supervisor = BackendSupervisor(
              executable: '/app/backend/bastide-backend',
              generateToken: () => 'launch-token-${processes.length}',
              startProcess: (exe, args, {environment}) async {
                tokens.add(environment!['BASTIDE_SESSION_TOKEN']!);
                final process = FakeProcess();
                processes.add(process);
                return process;
              },
            );
            ref.onDispose(supervisor.stop);
            return supervisor;
          }),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        ],
        child: const BastideApp(),
      ),
    );
    await tester.pump();
  }

  // The startup spinner never settles, so frames are pumped one by one.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the backend dies while the app is open, the crash screen shows, '
      'and « Réessayer » brings the app back on a new process', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('startupLoading')), findsOneWidget);

    processes.single.printOut('READY 52144 0.1.0');
    await settle(tester);
    expect(find.byKey(const Key('authPrivacyLine')), findsOneWidget);

    processes.single.exit(1);
    await settle(tester);
    expect(find.byKey(const Key('authPrivacyLine')), findsNothing);
    expect(find.byKey(const Key('startupFailureTitle')), findsOneWidget);
    expect(find.byKey(const Key('startupRetry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('startupRetry')));
    await settle(tester);
    expect(processes, hasLength(2));
    expect(find.byKey(const Key('startupLoading')), findsOneWidget);

    processes.last.printOut('READY 52200 0.1.0');
    await settle(tester);
    expect(find.byKey(const Key('startupFailureTitle')), findsNothing);
    expect(find.byKey(const Key('authPrivacyLine')), findsOneWidget);

    // Nothing calls the dead port or reuses its token.
    expect(tokens, ['launch-token-0', 'launch-token-1']);
    final api = ProviderScope.containerOf(
      tester.element(find.byType(BastideApp)),
    ).read(apiClientProvider);
    expect(api.baseUrl, Uri.parse('http://127.0.0.1:52200/api/v1'));
    expect(api.sessionToken, 'launch-token-1');
  });
}
