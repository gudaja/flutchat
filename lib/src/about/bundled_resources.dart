import 'package:flutter/foundation.dart';

/// Skąd ekran „O programie” bierze treść licencji zasobu.
enum LicenseSource {
  /// Plik z treścią dołączony jako zasób ([BundledResource.licenseAsset]).
  asset,

  /// Wpis pakietu w `LicenseRegistry` (Flutter dołącza licencje pakietów sam).
  package,
}

/// Zasób dołączony do repozytorium (font, ikona, dane, plik web) z licencją. Test
/// `test/about/bundled_resources_test.dart` nie przepuszcza zasobu bez wpisu tutaj.
@immutable
final class BundledResource {
  const BundledResource({
    required this.name,
    required this.license,
    required this.files,
    required this.source,
    this.licenseAsset,
    this.licensePackage,
    this.origin,
  });

  /// Nazwa (rzeczownik własny, bez tłumaczenia).
  final String name;

  /// Identyfikator SPDX licencji.
  final String license;

  /// Ścieżki od katalogu głównego repozytorium; `*` to dowolny ciąg w nazwie pliku,
  /// `**` na końcu: wszystko pod katalogiem.
  final List<String> files;

  final LicenseSource source;

  /// Zasób z treścią licencji ([LicenseSource.asset]).
  final String? licenseAsset;

  /// Pakiet w `LicenseRegistry` ([LicenseSource.package]).
  final String? licensePackage;

  /// Skąd pochodzi (adres projektu).
  final String? origin;

  bool covers(String path) => files.any((pattern) => _matches(pattern, path));

  static bool _matches(String pattern, String path) {
    if (pattern.endsWith('/**')) {
      return path.startsWith(pattern.substring(0, pattern.length - 2));
    }
    final escaped = RegExp.escape(pattern).replaceAll(r'\*', '[^/]*');
    return RegExp('^$escaped\$').hasMatch(path);
  }
}

/// Wszystkie zasoby z repozytorium, które trafiają do programu.
const bundledResources = [
  BundledResource(
    name: 'Inter',
    license: 'OFL-1.1',
    files: ['packages/rc_ui/fonts/Inter-*.ttf'],
    source: LicenseSource.asset,
    licenseAsset: 'packages/rc_ui/fonts/LICENSE-Inter.txt',
    origin: 'https://rsms.me/inter/',
  ),
  BundledResource(
    name: 'Rocket.Chat Icons',
    license: 'MIT',
    files: ['packages/rc_ui/fonts/RocketChatIcons.ttf'],
    source: LicenseSource.asset,
    licenseAsset: 'packages/rc_ui/fonts/LICENSE-RocketChatIcons.txt',
    origin: 'https://github.com/RocketChat/fuselage',
  ),
  BundledResource(
    name: 'emojibase',
    license: 'MIT',
    files: [
      'packages/rc_core/lib/src/emoji/emoji_data.g.dart',
      'assets/emoji/**',
    ],
    source: LicenseSource.asset,
    licenseAsset: 'packages/rc_core/src/emoji/LICENSE-emojibase.txt',
    origin: 'https://emojibase.dev',
  ),
  BundledResource(
    // Przetłumaczone nazwy emoji w emojibase pochodzą z adnotacji CLDR.
    name: 'Unicode CLDR',
    license: 'Unicode-3.0',
    files: ['assets/emoji/**'],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-Unicode-CLDR.txt',
    origin: 'https://cldr.unicode.org',
  ),
  BundledResource(
    name: 'Noto Color Emoji',
    license: 'OFL-1.1',
    files: ['web/fonts/notocoloremoji/**'],
    source: LicenseSource.asset,
    licenseAsset: 'web/fonts/LICENSE-NotoColorEmoji.txt',
    origin: 'https://github.com/googlefonts/noto-emoji',
  ),
  BundledResource(
    name: 'Roboto',
    license: 'Apache-2.0',
    files: ['web/fonts/roboto/**'],
    source: LicenseSource.asset,
    licenseAsset: 'web/fonts/LICENSE-Roboto.txt',
    origin: 'https://github.com/googlefonts/roboto-classic',
  ),
  BundledResource(
    name: 'Flutter',
    license: 'BSD-3-Clause',
    files: [
      'web/flutter_bootstrap.js',
      // Pusty obrazek startowy i opisy zestawów z szablonu projektu Fluttera.
      'ios/Runner/Assets.xcassets/LaunchImage.imageset/**',
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json',
      'macos/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json',
    ],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-Flutter.txt',
    origin: 'https://github.com/flutter/flutter',
  ),
  BundledResource(
    name: 'sqlite3',
    license: 'MIT',
    files: ['web/sqlite3.wasm'],
    source: LicenseSource.package,
    licensePackage: 'sqlite3',
    origin: 'https://github.com/simolus3/sqlite3.dart',
  ),
  BundledResource(
    // Biblioteka natywna (Android, iOS, Linux, macOS, Windows) z wydania pakietu sqlite3,
    // wybrana w sekcji `hooks` pliku pubspec.yaml (szyfrowanie bazy, F-09). Pakiet dołącza
    // licencję swojego kodu, a nie tej biblioteki; w repozytorium nie ma jej plików.
    name: 'SQLite3 Multiple Ciphers',
    license: 'MIT',
    files: [],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-SQLite3MultipleCiphers.txt',
    origin: 'https://github.com/utelle/SQLite3MultipleCiphers',
  ),
  BundledResource(
    // Biblioteka natywna (Android, iOS, Linux, macOS, Windows) i moduł WebAssembly podglądu
    // PDF (pakiety pdfrx, pdfium_flutter, pdfium_dart). Pakiety dołączają tylko licencje
    // swojego kodu: teksty PDFium i wkompilowanych w nią składników (FreeType, ICU,
    // libjpeg-turbo, OpenJPEG, libpng, zlib, Little CMS, Abseil…) są w jednym pliku.
    name: 'PDFium',
    license:
        'BSD-3-Clause AND Apache-2.0 AND FTL AND Unicode-3.0 AND MIT AND '
        'BSD-2-Clause AND IJG AND Zlib AND libpng-2.0 AND BSL-1.0',
    files: [],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-PDFium.txt',
    origin: 'https://pdfium.googlesource.com/pdfium/',
  ),
  BundledResource(
    // Gotowe biblioteki z media_kit_libs_* (Android, iOS, macOS, Windows; nie Linux i web).
    // Paczki nie zawierają żadnych tekstów licencji, a LGPL wymaga ich i wskazania źródeł
    // (docs/licencje-natywne.md).
    name: 'libmpv, FFmpeg',
    license:
        'LGPL-2.1-or-later AND LGPL-3.0-or-later AND Apache-2.0 AND FTL AND '
        'ISC AND MIT AND BSD-2-Clause',
    files: [],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-libmpv-FFmpeg.txt',
    origin: 'https://github.com/media-kit/media-kit',
  ),
  BundledResource(
    // Biblioteki wlinkowane w libmpv-2.dll. Treść LGPL, GPL-3.0 i Apache-2.0 jest we wpisie wyżej.
    name: 'libmpv for Windows: components',
    license:
        'LGPL-3.0-or-later AND LGPL-2.1-or-later AND Apache-2.0 AND FTL AND ISC AND MIT AND '
        'BSD-2-Clause AND BSD-3-Clause AND IJG AND Zlib AND WTFPL',
    files: [],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-libmpv-Windows.txt',
    origin: 'https://github.com/media-kit/libmpv-win32-video-build',
  ),
  BundledResource(
    // Kod czytnika DWG w pakiecie cad_drawing_reader (MED-22) jest przeniesiony z ACadSharp.
    // Lista licencji Fluttera pokazuje tylko plik LICENSE pakietu, a nota o ACadSharp jest
    // w jego THIRD_PARTY_NOTICES.md: jej kopia jest zasobem programu.
    name: 'ACadSharp (cad_drawing_reader)',
    license: 'MIT',
    files: [],
    source: LicenseSource.asset,
    licenseAsset: 'assets/licenses/LICENSE-ACadSharp.txt',
    origin: 'https://github.com/DomCR/ACadSharp',
  ),
  BundledResource(
    name: 'drift',
    license: 'MIT',
    files: ['web/drift_worker.js'],
    source: LicenseSource.package,
    licensePackage: 'drift',
    origin: 'https://github.com/simolus3/drift',
  ),
  BundledResource(
    name: 'flutchat',
    license: 'MIT',
    files: [
      // Nakładki licznika na pasku zadań Windows.
      'assets/badge/*.ico',
      // Znak aplikacji i ikony z niego (tool/gen_app_icons.py).
      'assets/logo/*',
      'web/favicon.png',
      'web/icons/*.png',
      'android/app/src/main/res/mipmap-*/ic_launcher.png',
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png',
      'macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png',
    ],
    source: LicenseSource.asset,
    licenseAsset: 'LICENSE',
  ),
];
