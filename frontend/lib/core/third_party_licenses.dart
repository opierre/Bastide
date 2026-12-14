import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Lucide notice, for the icons drawn from it, bundled as an asset (see `pubspec.yaml`).
const lucideLicenseAsset = 'assets/licenses/lucide/LICENSE';

/// The Geist and Geist Mono OFL texts, bundled next to the fonts.
const geistLicenseAsset = 'assets/fonts/Geist/OFL.txt';
const geistMonoLicenseAsset = 'assets/fonts/GeistMono/OFL.txt';

/// Adds the notices Flutter can't collect on its own to [LicenseRegistry].
///
/// The Bastide icons are drawn from Lucide's, which are ISC: the notice must
/// appear in every copy, and no package brings it, so the app registers it. The Geist fonts are bundled as plain assets, not
/// through a package, and the SIL Open Font License requires its text to
/// travel with them.
void registerThirdPartyLicenses() {
  _addAssetLicense('Lucide', lucideLicenseAsset);
  _addAssetLicense('Geist', geistLicenseAsset);
  _addAssetLicense('Geist Mono', geistMonoLicenseAsset);
}

void _addAssetLicense(String package, String asset) {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(asset);
    yield LicenseEntryWithLineBreaks([package], text);
  });
}
