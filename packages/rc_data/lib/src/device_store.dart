import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';

/// Szkice pól wiadomości w tabeli `server_cache` (bez nowej wersji schematu): `kind` =
/// `draft`, klucz pokoju albo wątku, wartość JSON `{text, base}`. Usunięcie danych konta
/// po wylogowaniu usuwa je razem z resztą.
extension DraftStore on LocalStore {
  static const _kind = 'draft';

  Future<Map<String, StoredDraft>> readDrafts() async {
    final rows = await (db.select(
      db.serverCache,
    )..where((r) => r.kind.equals(_kind))).get();
    return {for (final row in rows) row.id: ?_decode(row.value)};
  }

  Future<void> saveDraft(String key, StoredDraft? draft) async {
    if (isWiped) return;
    if (draft == null) {
      await (db.delete(
        db.serverCache,
      )..where((r) => r.kind.equals(_kind) & r.id.equals(key))).go();
      return;
    }
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: _kind,
            id: key,
            value: jsonEncode({'text': draft.text, 'base': draft.base}),
          ),
        );
  }

  static StoredDraft? _decode(String value) {
    try {
      return switch (jsonDecode(value)) {
        {'text': final String text, 'base': final String? base} => (
          text: text,
          base: base,
        ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }
}

/// Przerwane wysyłki plików w tabeli `server_cache`: `kind` = `upload`, klucz to id zadania,
/// wartość JSON aplikacji.
extension PendingUploadStore on LocalStore {
  static const _kind = 'upload';

  Future<Map<String, Json>> readPendingUploads() async {
    final rows = await (db.select(
      db.serverCache,
    )..where((r) => r.kind.equals(_kind))).get();
    return {
      for (final row in rows)
        row.id: ?switch (_tryDecode(row.value)) {
          final Json json => json,
          _ => null,
        },
    };
  }

  Future<void> savePendingUpload(String id, Json? upload) async {
    if (isWiped) return;
    if (upload == null) {
      await (db.delete(
        db.serverCache,
      )..where((r) => r.kind.equals(_kind) & r.id.equals(id))).go();
      return;
    }
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: _kind,
            id: id,
            value: jsonEncode(upload),
          ),
        );
  }

  static Object? _tryDecode(String value) {
    try {
      return jsonDecode(value);
    } on FormatException {
      return null;
    }
  }
}

/// Lista pobrań (SYS-09) w tabeli `server_cache`: `kind` = `download`, klucz to id wpisu,
/// wartość JSON aplikacji (nazwa pliku, adres, miejsce zapisu, stan). W bazie konta, więc
/// nazwy plików są szyfrowane razem z bazą, gdy użytkownik włączył jej szyfrowanie,
/// a wylogowanie usuwa je z resztą danych.
extension DownloadRecordStore on LocalStore {
  static const _kind = 'download';

  Future<Map<String, Json>> readDownloads() async {
    final rows = await (db.select(
      db.serverCache,
    )..where((r) => r.kind.equals(_kind))).get();
    return {
      for (final row in rows)
        row.id: ?switch (PendingUploadStore._tryDecode(row.value)) {
          final Json json => json,
          _ => null,
        },
    };
  }

  Future<void> saveDownload(String id, Json? record) async {
    if (isWiped) return;
    if (record == null) {
      await (db.delete(
        db.serverCache,
      )..where((r) => r.kind.equals(_kind) & r.id.equals(id))).go();
      return;
    }
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: _kind,
            id: id,
            value: jsonEncode(record),
          ),
        );
  }
}
