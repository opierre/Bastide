import 'package:bastide/core/backend/backend_connection.dart';
import 'package:bastide/core/backend/backend_supervisor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_process.dart';

class _Launch {
  String? executable;
  List<String>? arguments;
  Map<String, String>? environment;
}

void main() {
  late FakeProcess process;
  late _Launch launch;

  BackendSupervisor supervisor({
    String? executable = '/app/backend/bastide-backend',
    Duration readyTimeout = const Duration(seconds: 5),
  }) {
    return BackendSupervisor(
      executable: executable,
      generateToken: () => 'launch-token',
      readyTimeout: readyTimeout,
      startProcess: (exe, args, {environment}) async {
        launch
          ..executable = exe
          ..arguments = args
          ..environment = environment;
        return process;
      },
    );
  }

  Future<BackendFailure> failureOf(Future<Object?> future) async {
    try {
      await future;
    } on BackendFailure catch (failure) {
      return failure;
    }
    fail('expected a BackendFailure');
  }

  setUp(() {
    process = FakeProcess();
    launch = _Launch();
  });

  test('ready: parses the handshake into a connection', () async {
    final starting = supervisor().start();
    process.printOut('READY 52144 0.1.0');

    final connection = await starting;
    expect(connection.baseUrl, Uri.parse('http://127.0.0.1:52144/api/v1'));
    expect(connection.version, '0.1.0');
    expect(connection.sessionToken, 'launch-token');
  });

  test('passes the token in the environment, never in argv', () async {
    final starting = supervisor().start();
    process.printOut('READY 52144 0.1.0');
    await starting;

    expect(launch.executable, '/app/backend/bastide-backend');
    expect(launch.arguments, ['--port', '0', '--exit-on-stdin-close']);
    expect(launch.environment, {'BASTIDE_SESSION_TOKEN': 'launch-token'});
    expect(launch.arguments!.join(' '), isNot(contains('launch-token')));
  });

  test('crash: an exit before the handshake carries the exit code', () async {
    final starting = supervisor().start();
    process.printErr('Traceback (most recent call last):');
    process.exit(1);

    final failure = await failureOf(starting);
    expect(failure.kind, BackendFailureKind.crashed);
    expect(failure.exitCode, 1);
  });

  test('schema too new: exit code 10 is told apart from a crash', () async {
    final starting = supervisor().start();
    process.printErr('FATAL DATABASE_SCHEMA_TOO_NEW');
    process.exit(exitSchemaTooNew);

    final failure = await failureOf(starting);
    expect(failure.kind, BackendFailureKind.schemaTooNew);
  });

  test('timeout: a silent backend is killed and reported', () async {
    final failure = await failureOf(
      supervisor(readyTimeout: const Duration(milliseconds: 20)).start(),
    );

    expect(failure.kind, BackendFailureKind.timeout);
    expect(process.killed, isTrue);
  });

  test('bad handshake: another first line is refused and killed', () async {
    final starting = supervisor().start();
    process.printOut('Serving on port 52144');

    final failure = await failureOf(starting);
    expect(failure.kind, BackendFailureKind.badHandshake);
    expect(failure.detail, 'Serving on port 52144');
    expect(process.killed, isTrue);
  });
}
