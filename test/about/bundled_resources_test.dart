// PUB-06: każdy zasób z repozytorium, który trafia do programu, ma wpis o licencji
// z jej treścią (`bundledResources`). Nowy font, ikona albo plik danych bez wpisu
// zatrzymuje ten test.
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/about/bundled_resources.dart';
import 'package:flutchat/src/app/licenses.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pliki z treścią licencji i opisy pochodzenia: same nie potrzebują wpisu.
bool _isLicenseText(String path) {
  final name = path.split('/').last;
  return name.startsWith('LICENSE') ||
      name == 'README.md' ||
      name == 'SHA256SUMS';
}

/// Pliki web napisane w projekcie (strona startowa i manifest), nie zasoby z zewnątrz.
const _projectWebFiles = {'web/index.html', 'web/manifest.json'};

List<String> _filesUnder(String dir) {
  final root = Directory(dir);
  if (!root.existsSync()) return const [];
  return [
    for (final entity in root.listSync(recursive: true))
      if (entity is File) entity.path.replaceAll(r'\', '/'),
  ]..sort();
}

/// Zasoby i fonty z sekcji `flutter:` pliku `pubspec.yaml` pakietu w katalogu [dir].
List<String> _declaredAssets(String dir) {
  final pubspec = File('$dir/pubspec.yaml');
  if (!pubspec.existsSync()) return const [];
  final lines = pubspec.readAsLinesSync();
  final start = lines.indexWhere((line) => line == 'flutter:');
  if (start < 0) return const [];
  final prefix = dir == '.' ? '' : '$dir/';
  final paths = <String>[];
  for (final line in lines.skip(start + 1)) {
    if (line.isNotEmpty && !line.startsWith(' ') && !line.startsWith('#')) {
      break;
    }
    final font = RegExp(r'^\s+- asset:\s*(\S+)\s*$').firstMatch(line);
    final asset = RegExp(r'^\s+-\s+([^\s:#]+)\s*$').firstMatch(line);
    final path = font?.group(1) ?? asset?.group(1);
    if (path == null) continue;
    // Zasoby innego pakietu (`packages/<pakiet>/…`) leżą w jego `lib/`.
    final local = path.startsWith('packages/') && dir == '.'
        ? path.replaceFirstMapped(
            RegExp(r'^packages/([^/]+)/'),
            (m) => 'packages/${m[1]}/lib/',
          )
        : '$prefix$path';
    paths.addAll(local.endsWith('/') ? _filesUnder(local) : [local]);
  }
  return paths;
}

/// Wszystkie zasoby dołączane do programu: zadeklarowane w pakietach, katalog `assets/`,
/// pliki web i ikony platform.
List<String> _bundledFiles() => {
  for (final dir in [
    '.',
    ...Directory('packages').listSync().map((e) => e.path),
  ])
    ..._declaredAssets(dir.replaceAll(r'\', '/')),
  ..._filesUnder('assets'),
  ..._filesUnder('web'),
  // Grafiki Androida; pliki XML to ustawienia, nie zasoby z zewnątrz.
  ..._filesUnder('android/app/src/main/res').where((p) => !p.endsWith('.xml')),
  ..._filesUnder('ios/Runner/Assets.xcassets'),
  ..._filesUnder('macos/Runner/Assets.xcassets'),
}.where((p) => !_isLicenseText(p) && !_projectWebFiles.contains(p)).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('każdy zasób ma wpis o licencji', () {
    final files = _bundledFiles();
    expect(files, isNotEmpty);
    expect(files, contains('packages/rc_ui/fonts/Inter-Regular.ttf'));
    expect(files, contains('assets/emoji/names_pl.txt'));
    final missing = [
      for (final file in files)
        if (!bundledResources.any((r) => r.covers(file))) file,
    ];
    expect(
      missing,
      isEmpty,
      reason:
          'Dopisz zasób z licencją do bundledResources '
          '(lib/src/about/bundled_resources.dart).',
    );
  });

  test('nazwy emoji z CLDR mają też licencję Unicode', () {
    // emojibase bierze przetłumaczone nazwy z Unicode CLDR; jego licencja wymaga
    // dołączenia informacji o prawach autorskich do danych.
    for (final file in [
      'assets/emoji/names_pl.txt',
      'assets/emoji/names_en.txt',
    ]) {
      final licenses = [
        for (final r in bundledResources)
          if (r.covers(file)) r.license,
      ];
      expect(licenses, containsAll(['MIT', 'Unicode-3.0']), reason: file);
    }
  });

  test('biblioteka SQLite wybrana w sekcji hooks ma wpis o licencji', () {
    // Pakiet sqlite3 dołącza tylko licencję swojego kodu; SQLite3 Multiple Ciphers (F-09)
    // ma własną licencję MIT, której treść musi być w programie.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('source: sqlite3mc'));
    final entry = bundledResources.singleWhere(
      (r) => r.name == 'SQLite3 Multiple Ciphers',
    );
    expect(entry.license, 'MIT');
    expect(assetLicenses[entry.name], entry.licenseAsset);
  });

  test('PDFium z podglądu PDF ma wpis z licencjami składników', () async {
    // pdfium_dart pobiera bibliotekę bez plików licencji (MED-14); ich treść jest w programie.
    final lock = File('pubspec.lock').readAsStringSync();
    expect(lock, contains('\n  pdfium_dart:\n'));
    final entry = bundledResources.singleWhere((r) => r.name == 'PDFium');
    expect(assetLicenses[entry.name], entry.licenseAsset);
    final text = await rootBundle.loadString(entry.licenseAsset!);
    for (final part in [
      'The PDFium Authors',
      'The FreeType Project LICENSE',
      'UNICODE LICENSE V3',
      'libjpeg-turbo',
      'OpenJPEG',
      'PNG Reference Library License',
      'Jean-loup Gailly and Mark Adler',
      'Little Color Management System',
      'Apache License',
    ]) {
      expect(text, contains(part), reason: part);
    }
  });

  test('libmpv i FFmpeg mają teksty LGPL i wskazane źródła', () async {
    // Paczki media_kit nie zawierają licencji, a LGPL wymaga tekstów i dostępu do źródeł.
    final lock = File('pubspec.lock').readAsStringSync();
    expect(lock, contains('\n  media_kit_libs_android_video:\n'));
    final entry = bundledResources.singleWhere(
      (r) => r.name == 'libmpv, FFmpeg',
    );
    expect(assetLicenses[entry.name], entry.licenseAsset);
    final text = await rootBundle.loadString(entry.licenseAsset!);
    for (final part in [
      'https://github.com/media-kit/libmpv-android-video-build',
      'https://ffmpeg.org/releases/ffmpeg-6.0.tar.xz',
      'GNU LESSER GENERAL PUBLIC LICENSE\n                       Version 2.1',
      'GNU LESSER GENERAL PUBLIC LICENSE\n                       Version 3',
      'GNU GENERAL PUBLIC LICENSE\n                       Version 3',
      'The FreeType Project LICENSE',
      'Apache License',
    ]) {
      expect(text, contains(part), reason: part);
    }
  });

  test(
    'składniki libmpv dla Windows mają licencje i archiwum źródeł',
    () async {
      final entry = bundledResources.singleWhere(
        (r) => r.name == 'libmpv for Windows: components',
      );
      expect(assetLicenses[entry.name], entry.licenseAsset);
      final text = await rootBundle.loadString(entry.licenseAsset!);
      for (final part in [
        'flutchat-libmpv-windows-sources.tar',
        'af821697a4d779bd6a09f9a5cf2fb6418d7ca2fd',
        '\n- uchardet ',
        '\nlibsoxr\n',
        '\nlibarchive\n',
        '\nLittle CMS\n',
        'GCC RUNTIME LIBRARY EXCEPTION',
      ]) {
        expect(text, contains(part), reason: part);
      }
    },
  );

  test(
    'nota ACadSharp z pakietu cad_drawing_reader jest w programie',
    () async {
      // Flutter dołącza tylko LICENSE pakietu; kod czytnika DWG jest przeniesiony z ACadSharp
      // (MIT), a nota o tym jest w THIRD_PARTY_NOTICES.md pakietu (MED-23).
      final entry = bundledResources.singleWhere(
        (r) => r.name.startsWith('ACadSharp'),
      );
      expect(entry.license, 'MIT');
      expect(assetLicenses[entry.name], entry.licenseAsset);
      final text = await rootBundle.loadString(entry.licenseAsset!);
      // Kopia zgodna z plikiem przypiętej wersji pakietu.
      final config = jsonDecode(
        File('.dart_tool/package_config.json').readAsStringSync(),
      ) as Map<String, Object?>;
      final package = (config['packages']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .singleWhere((p) => p['name'] == 'cad_drawing_reader');
      final root = Uri.parse(
        '${File('.dart_tool/package_config.json').absolute.uri}',
      ).resolve('${package['rootUri']}/');
      final notices = File.fromUri(root.resolve('THIRD_PARTY_NOTICES.md'))
          .readAsStringSync();
      expect(text, contains(notices.trim()));
      expect(text, contains('Albert Domenech'));
      expect(text, contains('DWG is a trademark of Autodesk, Inc.'));
    },
  );

  test('każdy wpis obejmuje istniejący plik', () {
    final files = _bundledFiles();
    for (final resource in bundledResources) {
      for (final pattern in resource.files) {
        final exists = pattern.contains('*')
            ? files.any(
                (f) => BundledResource(
                  name: '',
                  license: '',
                  files: [pattern],
                  source: LicenseSource.asset,
                ).covers(f),
              )
            : File(pattern).existsSync();
        expect(exists, isTrue, reason: '${resource.name}: $pattern');
      }
    }
  });

  test('treść licencji jest w programie', () async {
    for (final resource in bundledResources) {
      switch (resource.source) {
        case LicenseSource.asset:
          final text = await rootBundle.loadString(resource.licenseAsset!);
          expect(text.trim(), isNotEmpty, reason: resource.name);
        case LicenseSource.package:
          // Licencję pakietu z pub.dev Flutter dołącza sam, jeśli pakiet jest zależnością.
          final lock = File('pubspec.lock').readAsStringSync();
          expect(
            lock,
            contains('\n  ${resource.licensePackage}:\n'),
            reason: resource.name,
          );
      }
    }
  });

  test('licencje zasobów trafiają do listy licencji aplikacji', () {
    for (final resource in bundledResources) {
      if (resource.licenseAsset case final asset?) {
        expect(assetLicenses[resource.name], asset);
      }
    }
  });
}
