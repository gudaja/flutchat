@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:test/test.dart';

/// Wylogowanie na dysku: po `deleteEverything` w pliku bazy nie zostaje treść usuniętych
/// wierszy (np. odszyfrowanych wiadomości z pokoi szyfrowanych) w wolnych stronach.
void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('rc-wipe-'));
  tearDown(() => dir.delete(recursive: true));

  bool fileContains(String marker) {
    final needle = utf8.encode(marker);
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final bytes = entity.readAsBytesSync();
      outer:
      for (var i = 0; i + needle.length <= bytes.length; i++) {
        for (var j = 0; j < needle.length; j++) {
          if (bytes[i + j] != needle[j]) continue outer;
        }
        return true;
      }
    }
    return false;
  }

  test('usunięte dane nie zostają w pliku bazy', () async {
    const marker = 'ODSZYFROWANYZNACZNIK';
    final db = RcDatabase(NativeDatabase(File('${dir.path}/konto.sqlite')));
    // Kilka stron danych, żeby usunięcie zwolniło strony, a nie tylko komórki.
    await db.batch((batch) {
      for (var i = 0; i < 200; i++) {
        batch.customStatement('INSERT INTO rooms (id, json) VALUES (?, ?)', [
          'r$i',
          '{"msg":"$marker $i ${'x' * 200}"}',
        ]);
      }
    });
    await db.customSelect('SELECT 1').get();
    expect(fileContains(marker), isTrue, reason: 'kontrola: dane są w pliku');

    await db.deleteEverything();
    await db.close();

    expect(fileContains(marker), isFalse);
  });
}
