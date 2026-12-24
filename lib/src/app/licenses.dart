import 'package:flutchat/src/about/bundled_resources.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Licencje zasobów dołączonych do repo z treścią w pliku (pakiety z pub.dev Flutter dodaje
/// sam): nazwa → zasób z treścią.
final assetLicenses = {
  for (final resource in bundledResources)
    resource.name: ?resource.licenseAsset,
};

/// Dodaje [assetLicenses] do listy licencji aplikacji. Pliki są czytane dopiero przy jej otwarciu.
void registerAssetLicenses() => LicenseRegistry.addLicense(() async* {
  for (final MapEntry(key: name, value: path) in assetLicenses.entries) {
    yield LicenseEntryWithLineBreaks([
      name,
    ], await rootBundle.loadString(path, cache: false));
  }
});
