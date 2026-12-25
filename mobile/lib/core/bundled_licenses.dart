import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Font packages shipped with the app and the asset that holds their licence.
const _bundledLicenses = {
  'Barlow': 'assets/licenses/barlow_ofl.txt',
  'JetBrains Mono': 'assets/licenses/jetbrains_mono_ofl.txt',
  'Phosphor Icons': 'assets/licenses/phosphor_mit.txt',
};

/// Adds the font licences to Flutter's licence page. The files are read only
/// when that page is opened.
void registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: package, value: asset)
        in _bundledLicenses.entries) {
      yield LicenseEntryWithLineBreaks([
        package,
      ], await rootBundle.loadString(asset));
    }
  });
}
