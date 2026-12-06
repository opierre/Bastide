// Repo guard: the frontend's dependency rules (see the architecture skill).
//
// - lib/core imports nothing from lib/features or the lib/app composition root.
// - A feature reaches another only through its published entry point,
//   lib/features/<name>/<name>.dart, and never reaches lib/app.
// - An entry point publishes only its own feature's files.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _directive = RegExp(r"^(?:import|export)\s+'([^']+)'", multiLine: true);

/// Every Dart file under [dir], as a `lib/...` path with forward slashes.
List<String> _dartFiles(String dir) =>
    Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.path.replaceAll(r'\', '/'))
        .where((path) => path.endsWith('.dart'))
        .toList()
      ..sort();

/// The `lib/...` paths [file] imports or exports, package and relative URIs
/// alike; SDK and other packages' URIs are left out.
Iterable<String> _targets(String file) sync* {
  final source = File(file).readAsStringSync();
  for (final match in _directive.allMatches(source)) {
    final uri = match.group(1)!;
    if (uri.startsWith('package:bastide/')) {
      yield 'lib/${uri.substring('package:bastide/'.length)}';
    } else if (!uri.contains(':')) {
      yield Uri.parse(file).resolve(uri).path;
    }
  }
}

/// The feature a `lib/features/<name>/...` path belongs to, else `null`.
String? _featureOf(String path) {
  final segments = path.split('/');
  return segments.length > 3 &&
          segments[0] == 'lib' &&
          segments[1] == 'features'
      ? segments[2]
      : null;
}

bool _isAppRoot(String path) => path.startsWith('lib/app/');

void main() {
  test('core imports no feature and not the app composition root', () {
    final violations = [
      for (final file in _dartFiles('lib/core'))
        for (final target in _targets(file))
          if (_featureOf(target) != null || _isAppRoot(target))
            '$file -> $target',
    ];
    expect(violations, isEmpty);
  });

  test('a feature reaches another only through its entry point', () {
    final violations = <String>[];
    for (final file in _dartFiles('lib/features')) {
      final feature = _featureOf(file)!;
      final isEntryPoint = file == 'lib/features/$feature/$feature.dart';
      for (final target in _targets(file)) {
        final other = _featureOf(target);
        if (_isAppRoot(target)) {
          violations.add('$file -> $target');
        } else if (other == null || other == feature) {
          continue;
        } else if (isEntryPoint ||
            target != 'lib/features/$other/$other.dart') {
          // An entry point publishes its own feature only; anything else
          // goes through the other feature's entry point.
          violations.add('$file -> $target');
        }
      }
    }
    expect(violations, isEmpty);
  });
}
