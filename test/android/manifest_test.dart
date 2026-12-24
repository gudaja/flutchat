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

  test('„Udostępnij” trafia do aktywności pośredniej, nie do MainActivity', () {
    // SYS-05: MainActivity (singleTop) z filtrem SEND startowałaby drugi raz w zadaniu
    // aplikacji udostępniającej, z drugim silnikiem Fluttera i drugą bazą.
    final activities = {
      for (final m in RegExp(
        r'<activity\b([^>]*?)(?:/>|>(.*?)</activity>)',
        dotAll: true,
      ).allMatches(manifest))
        RegExp(r'android:name="([^"]+)"').firstMatch(m.group(1)!)!.group(1)!:
            '${m.group(1)}${m.group(2) ?? ''}',
    };
    final share = activities['.ShareActivity'];
    expect(share, isNotNull);
    for (final action in ['SEND', 'SEND_MULTIPLE']) {
      expect(
        share,
        matches(
          RegExp(
            '<action android:name="android.intent.action.$action"/>\\s*'
            '<category android:name="android.intent.category.DEFAULT"/>\\s*'
            '<data android:mimeType="\\*/\\*"/>',
          ),
        ),
        reason: action,
      );
    }
    expect(share, contains('android:theme="@android:style/Theme.NoDisplay"'));
    expect(share, contains('android:noHistory="true"'));
    expect(share, contains('android:taskAffinity=""'));
    expect(activities['.MainActivity'], isNot(contains('action.SEND')));
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/gudaja/flutchat/ShareActivity.kt',
    ).readAsStringSync();
    expect(kotlin, contains('FLAG_GRANT_READ_URI_PERMISSION'));
    expect(kotlin, contains('FLAG_ACTIVITY_NEW_TASK'));
  });

  test('kopiowanie udostępnionych plików przyjmuje tylko content:// od innych', () {
    // file:// i dostawca tej aplikacji dawałyby obcej aplikacji nasze prywatne pliki
    // (baza, klucze), które poszłyby na serwer.
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/gudaja/flutchat/ShareInChannel.kt',
    ).readAsStringSync();
    expect(
      kotlin,
      contains(
        'if (uri.scheme != ContentResolver.SCHEME_CONTENT) return false',
      ),
    );
    expect(kotlin, contains('provider.packageName != context.packageName'));
    expect(kotlin, contains('noBackupFilesDir'));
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

  test('f43: bez zbędnych uprawnień bibliotek, dostawca tylko własnych plików', () {
    // open_filex dopisuje dostęp do pamięci, multimediów i instalowania pakietów;
    // otwieramy tylko własne pliki z pamięci podręcznej.
    for (final permission in [
      'READ_EXTERNAL_STORAGE',
      'READ_MEDIA_IMAGES',
      'READ_MEDIA_VIDEO',
      'READ_MEDIA_AUDIO',
      'READ_MEDIA_VISUAL_USER_SELECTED',
      'REQUEST_INSTALL_PACKAGES',
    ]) {
      expect(
        manifest,
        contains(
          '<uses-permission android:name="android.permission.$permission" '
          'tools:node="remove"/>',
        ),
        reason: permission,
      );
    }
    // Zdjęcie robi aplikacja aparatu: bez CAMERA image_picker nie pyta o zgodę.
    expect(manifest, isNot(contains('android.permission.CAMERA')));
    expect(manifest, isNot(contains('ACCESS_MEDIA_LOCATION')));
    expect(manifest, contains('android.permission.USE_BIOMETRIC'));

    final provider = RegExp(
      r'<provider\b[^>]*com\.crazecoder\.openfile\.FileProvider.*?</provider>',
      dotAll: true,
    ).firstMatch(manifest)?[0];
    expect(provider, isNotNull);
    expect(provider, contains('android:exported="false"'));
    expect(provider, contains('tools:replace="android:resource"'));
    final paths = RegExp(r'android:resource="@xml/(\w+)"')
        .firstMatch(provider!)!
        .group(1)!;
    final xml = resource('@xml/$paths');
    final entries = RegExp(r'<([\w-]+-path)\b([^>]*)/>')
        .allMatches(xml)
        .toList();
    expect(entries, hasLength(1), reason: 'jeden katalog');
    expect(entries.single.group(1), 'cache-path');
    expect(entries.single.group(2), contains('path="flutchat-open/"'));
  });

  test(
    'jeden silnik Fluttera na proces, niezniszczony razem z aktywnością',
    () {
      // Silnik niszczony przez „wstecz” zostawiał w libmpv adres nieistniejącego kodu Darta
      // i następny film kończył proces (SIGSEGV w `ff_mediacodec_dec_init`).
      final kotlin = File(
        'android/app/src/main/kotlin/io/github/gudaja/flutchat/MainActivity.kt',
      ).readAsStringSync();
      // Sam `provideFlutterEngine` nie wystarcza: fragment i tak niszczy taki silnik.
      expect(
        kotlin,
        contains('override fun getCachedEngineId(): String = ENGINE'),
      );
      expect(
        kotlin,
        contains('override fun shouldDestroyEngineWithHost(): Boolean = false'),
      );
      expect(kotlin, isNot(contains('super.configureFlutterEngine')));
      // Dotknięte powiadomienie przy nowej aktywności i działającym Darcie.
      expect(kotlin, contains('activityControlSurface.onNewIntent(intent)'));
      final plugin = RegExp(r'"(SELECT_\w+)"')
          .allMatches(kotlin)
          .map((m) => m[1]);
      expect(plugin, {'SELECT_NOTIFICATION', 'SELECT_FOREGROUND_NOTIFICATION'});
    },
  );

  test('f43: odcisk palca wymaga FragmentActivity z motywem AppCompat', () {
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/gudaja/flutchat/MainActivity.kt',
    ).readAsStringSync();
    expect(kotlin, contains('class MainActivity : FlutterFragmentActivity()'));
    for (final dir in ['values', 'values-night']) {
      final styles = File('android/app/src/main/res/$dir/styles.xml')
          .readAsStringSync();
      final parents = RegExp(r'parent="@style/([^"]+)"')
          .allMatches(styles)
          .map((m) => m.group(1)!);
      expect(parents, isNotEmpty, reason: dir);
      for (final parent in parents) {
        expect(parent, startsWith('Theme.AppCompat'), reason: '$dir: $parent');
      }
    }
  });

  test('f43: opisy aparatu i Face ID w Info.plist (iOS)', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    String? value(String key) =>
        RegExp('<key>$key</key>\\s*<string>([^<]+)</string>')
            .firstMatch(plist)
            ?.group(1);
    for (final key in [
      'NSCameraUsageDescription',
      'NSMicrophoneUsageDescription',
      'NSFaceIDUsageDescription',
    ]) {
      expect(value(key), isNotNull, reason: key);
    }
    // Galeria (image_picker na iOS 14+ to PHPicker bez zgody; starsze pytają o bibliotekę).
    expect(value('NSPhotoLibraryUsageDescription'), isNotNull);
  });
}
