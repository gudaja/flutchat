import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Licencje zasobów dołączonych do repo (pakiety z pub.dev Flutter dodaje sam).
const assetLicenses = {
  'Inter': 'packages/rc_ui/fonts/LICENSE-Inter.txt',
  'Rocket.Chat Icons': 'packages/rc_ui/fonts/LICENSE-RocketChatIcons.txt',
  'emojibase': 'packages/rc_core/src/emoji/LICENSE-emojibase.txt',
};

/// Dodaje [assetLicenses] do listy licencji aplikacji. Pliki są czytane dopiero przy jej otwarciu.
void registerAssetLicenses() => LicenseRegistry.addLicense(() async* {
  for (final MapEntry(key: name, value: path) in assetLicenses.entries) {
    yield LicenseEntryWithLineBreaks([
      name,
    ], await rootBundle.loadString(path, cache: false));
  }
});
