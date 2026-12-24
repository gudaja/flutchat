import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tekst wiadomości, którego nie może być w pliku zaszyfrowanej bazy.
const secretText = 'Tajemnica-Zażółć-42';

/// Otwarcie bez migracji drift (surowe tabele testu).
final class RawUser implements QueryExecutorUser {
  const RawUser();

  @override
  int get schemaVersion => 0;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

QueryExecutor openRaw(String path, {String? key}) => NativeDatabase(
  File(path),
  enableMigrations: false,
  setup: key == null ? null : (db) => applyDatabaseKey(db.execute, key),
);

/// Baza z tabelą wiadomości, indeksem pełnotekstowym z wyzwalaczami i wersją schematu.
Future<void> createSampleDatabase(String path, {int rows = 50}) async {
  final db = openRaw(path);
  await db.ensureOpen(const RawUser());
  await db.runCustom('PRAGMA user_version = 7');
  await db.runCustom(
    'CREATE TABLE messages (id INTEGER PRIMARY KEY, text TEXT)',
  );
  await db.runCustom(
    "CREATE VIRTUAL TABLE message_fts USING fts5(text, content='messages', "
    "content_rowid='id')",
  );
  await db.runCustom(
    'CREATE TRIGGER messages_ai AFTER INSERT ON messages BEGIN '
    'INSERT INTO message_fts (rowid, text) VALUES (new.id, new.text); END',
  );
  await db.runInsert('INSERT INTO messages (id, text) VALUES (?, ?)', [
    1,
    'ala ma kota i $secretText',
  ]);
  for (var i = 2; i <= rows; i++) {
    await db.runInsert('INSERT INTO messages (id, text) VALUES (?, ?)', [
      i,
      'wiadomość numer $i ${'x' * (i % 40)}',
    ]);
  }
  await db.close();
}

Future<List<String>> readSample(String path, {String? key}) async {
  final db = openRaw(path, key: key);
  try {
    await db.ensureOpen(const RawUser());
    final rows = await db.runSelect(
      'SELECT id, text FROM messages ORDER BY id',
      [],
    );
    return [for (final row in rows) '${row['id']}:${row['text']}'];
  } finally {
    await db.close();
  }
}

Future<List<int>> searchSample(String path, String text, {String? key}) async {
  final db = openRaw(path, key: key);
  try {
    await db.ensureOpen(const RawUser());
    final rows = await db.runSelect(
      'SELECT rowid FROM message_fts WHERE message_fts MATCH ? ORDER BY rowid',
      [text],
    );
    return [for (final row in rows) row['rowid']! as int];
  } finally {
    await db.close();
  }
}

List<String> listFiles(Directory dir) => [
  for (final entity in dir.listSync())
    if (entity is File) entity.uri.pathSegments.last,
]..sort();

/// Żaden plik w katalogu nie ma nagłówka SQLite ani znanego tekstu (UTF-8 i UTF-16).
void expectNoPlaintext(Directory dir) {
  final needles = [
    utf8.encode('SQLite format 3'),
    utf8.encode(secretText),
    utf8.encode('ala ma kota'),
  ];
  for (final entity in dir.listSync()) {
    if (entity is! File) continue;
    final bytes = entity.readAsBytesSync();
    for (final needle in needles) {
      expect(
        _contains(bytes, needle),
        isFalse,
        reason:
            '${entity.uri.pathSegments.last} zawiera ${utf8.decode(needle)}',
      );
    }
  }
}

bool _contains(List<int> haystack, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}
