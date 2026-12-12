import 'package:bastide/core/third_party_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> registeredText(String package) async {
    final entries = await LicenseRegistry.licenses
        .where((entry) => entry.packages.contains(package))
        .toList();
    expect(entries, hasLength(1));
    return entries.single.paragraphs.map((p) => p.text).join('\n');
  }

  setUpAll(registerThirdPartyLicenses);

  test(
    'the Fluent UI System Icons MIT notice is bundled and registered',
    () async {
      final text = await registeredText('Fluent UI System Icons');
      expect(text, contains('MIT License'));
      expect(text, contains('Copyright (c) Microsoft Corporation.'));
    },
  );

  for (final font in ['Geist', 'Geist Mono']) {
    test('the $font OFL notice is bundled and registered', () async {
      final text = await registeredText(font);
      expect(text, contains('SIL Open Font License, Version 1.1'));
      expect(text, contains('The Geist Project Authors'));
    });
  }
}
