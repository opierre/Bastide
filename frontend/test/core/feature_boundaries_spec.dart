// A repo guard, not a user story: it keeps the frontend's dependency rules
// (the architecture skill) from eroding one import at a time.
//
// - `lib/core/` imports nothing from `lib/features/` or `lib/app/`.
// - A feature imports nothing from `lib/app/`.
// - Outside a feature, its files are reached only through its published entry
//   point, `lib/features/<feature>/<feature>.dart`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _directive = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

/// The `lib/`-relative path [uri] points at from [file], or `null` when it
/// leaves the app (`dart:`, another package).
String? _target(String file, String uri) {
  if (uri.startsWith('package:bastide/')) {
    return uri.substring('package:bastide/'.length);
  }
  if (uri.contains(':')) return null;
  final parts = file.split('/')..removeLast();
  for (final segment in uri.split('/')) {
    if (segment == '..') {
      parts.removeLast();
    } else if (segment != '.') {
      parts.add(segment);
    }
  }
  return parts.join('/');
}

/// The feature [path] belongs to, or `null` outside `features/`.
String? _featureOf(String path) {
  final parts = path.split('/');
  return parts.length > 2 && parts.first == 'features' ? parts[1] : null;
}

/// Why [file] may not reach [target], or `null` when it may.
String? _violation(String file, String target) {
  final fromCore = file.startsWith('core/');
  final targetFeature = _featureOf(target);
  if (target.startsWith('app/') && (fromCore || _featureOf(file) != null)) {
    return 'only the app itself depends on its composition root';
  }
  if (targetFeature == null) return null;
  if (fromCore) return 'core never imports a feature';
  if (_featureOf(file) == targetFeature) return null;
  final entryPoint = 'features/$targetFeature/$targetFeature.dart';
  return target == entryPoint ? null : 'go through $entryPoint';
}

void main() {
  test('core imports no feature, and features meet only at entry points', () {
    final violations = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    for (final file in files) {
      final path = file.path.replaceAll(r'\', '/').substring('lib/'.length);
      for (final match in _directive.allMatches(file.readAsStringSync())) {
        final target = _target(path, match.group(1)!);
        if (target == null) continue;
        final reason = _violation(path, target);
        if (reason != null) violations.add('lib/$path -> lib/$target: $reason');
      }
    }
    expect(files, isNotEmpty);
    expect(violations..sort(), isEmpty, reason: violations.join('\n'));
  });
}
