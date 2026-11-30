import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Lucide notice, bundled as an asset (see `pubspec.yaml`).
const lucideLicenseAsset = 'assets/licenses/lucide/LICENSE';

/// The Geist and Geist Mono OFL texts, bundled next to the fonts.
const geistLicenseAsset = 'assets/fonts/Geist/OFL.txt';
const geistMonoLicenseAsset = 'assets/fonts/GeistMono/OFL.txt';

/// Adds the notices Flutter can't collect on its own to [LicenseRegistry].
///
/// Flutter gathers each package's `LICENSE`, but the package that ships the
/// Lucide font (`lucide_icons_flutter`) carries only its own MIT licence. The
/// icons themselves are ISC, whose notice must appear in every copy, so the
/// app registers it itself. The Geist fonts are bundled as plain assets, not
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
