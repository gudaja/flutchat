// F-09 na urządzeniu (Android, też Linux): biblioteka SQLite3MultipleCiphers z paczki
// aplikacji, FTS5, przełączenie szyfrowania w katalogu danych aplikacji i klucz w prawdziwym
// systemowym magazynie haseł.
//
//   flutter test integration_test/database_cipher_device_test.dart -d <urządzenie>
import 'dart:io';

import 'package:flutchat/src/media/media_cache_io.dart' show appStoragePaths;
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/storage/database_cipher_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('szyfrowanie bazy na urządzeniu', (tester) async {
    await tester.runAsync(() async {
      expect(await cipherLibraryAvailable(), isTrue);

      final dir = Directory(
        '${appStoragePaths().kept}${Platform.pathSeparator}f42-proba',
      )..createSync(recursive: true);
      try {
        final files = DatabaseFiles(dir.path, 'konto_proba');
        await createSampleDatabase(files.path, rows: 2000);
        final before = await readSample(files.path);

        final keys = SecureDatabaseKeyStore();
        expect(await keys.available, isTrue);
        const account = 'f42-proba@https://example.invalid';
        final key = generateDatabaseKey();
        await keys.write(account, key);
        expect(await keys.read(account), key);

        final watch = Stopwatch()..start();
        await convertDatabase(files, fromKey: null, toKey: key);
        final encryptMs = watch.elapsedMilliseconds;
        expect(files.state(), DatabaseFileState.encrypted);
        expectNoPlaintext(dir);
        expect(await readSample(files.path, key: key), before);
        expect(await searchSample(files.path, key: key, 'kota'), [1]);
        expect(
          await databaseKeyMatches(files.path, generateDatabaseKey()),
          isFalse,
        );

        watch.reset();
        await convertDatabase(files, fromKey: key, toKey: null);
        final decryptMs = watch.elapsedMilliseconds;
        expect(files.state(), DatabaseFileState.plain);
        expect(await readSample(files.path), before);
        await keys.delete(account);
        expect(await keys.read(account), isNull);
        // ignore: avoid_print
        print(
          'F42 urządzenie: ${Platform.operatingSystem}, zaszyfrowanie '
          '$encryptMs ms, odszyfrowanie $decryptMs ms (2000 wierszy)',
        );
      } finally {
        dir.deleteSync(recursive: true);
      }
    });
  });
}
