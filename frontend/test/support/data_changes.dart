import 'package:bastide/core/changes/data_change.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records every change kind reported in [container] from now on, in order:
/// what a writer test asserts, rather than which views it reloads.
List<DataChange> recordDataChanges(ProviderContainer container) {
  final reported = <DataChange>[];
  for (final change in DataChange.values) {
    final subscription = container.listen(
      dataChangeCount(change),
      (_, _) => reported.add(change),
    );
    addTearDown(subscription.close);
  }
  return reported;
}
