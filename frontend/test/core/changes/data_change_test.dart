import 'package:bastide/core/changes/data_change.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A writer: what a feature controller does once its write has landed.
final _reporterProvider = Provider<void Function(DataChange)>(
  (ref) => ref.reportChange,
);

/// How many times each probe below was built.
final _builds = <String, int>{};

final _labelsReaderProvider = FutureProvider<int>((ref) async {
  ref.reloadOn(const {DataChange.labels});
  return _builds.update('labels', (n) => n + 1, ifAbsent: () => 1);
});

final _balancesReaderProvider = FutureProvider<int>((ref) async {
  ref.reloadOn(const {DataChange.balances});
  return _builds.update('balances', (n) => n + 1, ifAbsent: () => 1);
});

/// A reader with its own quiet refresh.
final _refreshed = <DataChange>[];

final _quietReaderProvider = FutureProvider<int>((ref) async {
  ref.reloadOn(const {DataChange.ledger}, refresh: _refreshed.add);
  return _builds.update('quiet', (n) => n + 1, ifAbsent: () => 1);
});

void main() {
  late ProviderContainer container;

  setUp(() {
    _builds.clear();
    _refreshed.clear();
    container = ProviderContainer();
    addTearDown(container.dispose);
    for (final provider in [
      _labelsReaderProvider,
      _balancesReaderProvider,
      _quietReaderProvider,
    ]) {
      container.listen(provider, (_, _) {});
    }
  });

  Future<void> report(DataChange change) async {
    container.read(_reporterProvider)(change);
    await container.read(_labelsReaderProvider.future);
    await container.read(_balancesReaderProvider.future);
    await container.read(_quietReaderProvider.future);
  }

  test('a report reloads the views of that kind and no other', () async {
    await report(DataChange.labels);

    expect(_builds, {'labels': 2, 'balances': 1, 'quiet': 1});
  });

  test('a reader with its own refresh is called instead of rebuilt', () async {
    await report(DataChange.ledger);

    expect(_refreshed, [DataChange.ledger]);
    expect(_builds['quiet'], 1);
  });

  test('a replaced profile rebuilds every reader, even quiet ones', () async {
    await report(DataChange.profile);

    expect(_builds, {'labels': 2, 'balances': 2, 'quiet': 2});
    expect(_refreshed, isEmpty);
  });

  test('a refresh nobody watches waits for a listener, once', () async {
    final idle = ProviderContainer();
    addTearDown(idle.dispose);
    await idle.read(_quietReaderProvider.future);
    _refreshed.clear();

    idle.read(_reporterProvider)(DataChange.ledger);
    idle.read(_reporterProvider)(DataChange.ledger);
    expect(_refreshed, isEmpty);

    idle.listen(_quietReaderProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(_refreshed, [DataChange.ledger]);
  });

  test('a reader nobody watches reloads on its next read', () async {
    final idle = ProviderContainer();
    addTearDown(idle.dispose);
    _builds.clear();
    await idle.read(_labelsReaderProvider.future);

    idle.read(_reporterProvider)(DataChange.labels);

    expect(await idle.read(_labelsReaderProvider.future), 2);
  });
}
