import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Fluent UI System Icons notice, bundled as an asset (see `pubspec.yaml`).
const fluentLicenseAsset = 'assets/licenses/fluentui/LICENSE';

/// The Geist and Geist Mono OFL texts, bundled next to the fonts.
const geistLicenseAsset = 'assets/fonts/Geist/OFL.txt';
const geistMonoLicenseAsset = 'assets/fonts/GeistMono/OFL.txt';

/// Adds the notices Flutter can't collect on its own to [LicenseRegistry].
///
/// The icons' MIT notice must appear in every copy, so the app registers it
/// under the icon set's own name rather than relying on the package entry
/// Flutter collects (`fluentui_system_icons`). The Geist fonts are bundled as plain assets, not
/// through a package, and the SIL Open Font License requires its text to
/// travel with them.
void registerThirdPartyLicenses() {
  _addAssetLicense('Fluent UI System Icons', fluentLicenseAsset);
  _addAssetLicense('Geist', geistLicenseAsset);
  _addAssetLicense('Geist Mono', geistMonoLicenseAsset);
}

void _addAssetLicense(String package, String asset) {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(asset);
    yield LicenseEntryWithLineBreaks([package], text);
  });
}
