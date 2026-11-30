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

  test('the Lucide ISC notice is bundled and registered', () async {
    final text = await registeredText('Lucide');
    expect(text, contains('ISC License'));
    expect(text, contains('Lucide Icons and Contributors'));
  });

  for (final font in ['Geist', 'Geist Mono']) {
    test('the $font OFL notice is bundled and registered', () async {
      final text = await registeredText(font);
      expect(text, contains('SIL Open Font License, Version 1.1'));
      expect(text, contains('The Geist Project Authors'));
    });
  }
}
