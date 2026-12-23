import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ustawienia manifestu Androida, których nie widać bez urządzenia (f28).
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();
  final application = RegExp(r'<application\b[^>]*>').firstMatch(manifest)![0]!;

  String? attribute(String name) =>
      RegExp('android:$name="([^"]*)"').firstMatch(application)?.group(1);

  String resource(String reference) {
    final name = reference.replaceFirst('@xml/', '');
    return File('android/app/src/main/res/xml/$name.xml').readAsStringSync();
  }

  test('kopia systemu nie wynosi sesji, kluczy E2EE ani bazy', () {
    // Baza (`app_flutter/*.sqlite`), preferencje i zaszyfrowany magazyn sesji
    // (`shared_prefs/FlutterSecure*`) trafiały do kopii w chmurze i na nowe urządzenie.
    expect(attribute('allowBackup'), 'false');
    final rules = attribute('dataExtractionRules');
    expect(
      rules,
      isNotNull,
      reason: 'Android 12+ przenosi dane mimo allowBackup',
    );
    final xml = resource(rules!);
    const domains = [
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_root',
      'device_file',
      'device_database',
      'device_sharedpref',
    ];
    for (final section in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$section\\b[^>]*>(.*?)</$section>',
        dotAll: true,
      ).firstMatch(xml)?.group(1);
      expect(body, isNotNull, reason: section);
      expect(body, isNot(contains('<include')), reason: section);
      for (final domain in domains) {
        expect(
          body,
          contains('<exclude domain="$domain" path="."'),
          reason: '$section: $domain',
        );
      }
    }
  });

  test('języki aplikacji w ustawieniach Androida 13+ to języki interfejsu', () {
    final config = attribute('localeConfig');
    expect(config, isNotNull);
    final declared = RegExp(r'<locale android:name="([^"]+)"')
        .allMatches(resource(config!))
        .map((m) => m.group(1))
        .toSet();
    final translated = Directory('lib/l10n')
        .listSync()
        .map((f) => RegExp(r'app_(\w+)\.arb$').firstMatch(f.path)?.group(1))
        .whereType<String>()
        .toSet();
    expect(declared, translated);
  });

  test('APK z --target-platform ma tylko biblioteki wybranych ABI', () {
    // `tool/build.sh apk-release` buduje dla arm64, a libmpv trafiał też do
    // `lib/armeabi-v7a` i `lib/x86_64` (bez `libflutter.so`).
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('findProperty("target-platform")'));
    expect(gradle, contains('abiFilters.clear()'));
    final mapped = {
      for (final m in RegExp(
        r'"(android-\w+)" to "([\w-]+)"',
      ).allMatches(gradle))
        m.group(1): m.group(2),
    };
    expect(mapped, {
      'android-arm': 'armeabi-v7a',
      'android-arm64': 'arm64-v8a',
      'android-x64': 'x86_64',
    });
  });
}
