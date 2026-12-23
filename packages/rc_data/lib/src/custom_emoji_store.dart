import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';

/// Zapamiętane własne emoji serwera: lista, czas serwera, do którego są aktualne, i czas
/// urządzenia ostatniego udanego pobrania.
typedef StoredCustomEmoji = ({
  List<CustomEmoji> emojis,
  DateTime? syncedUntil,
  DateTime? checkedAt,
});

/// Własne emoji i ostatnio używane emoji w tabeli `server_cache` (bez nowej wersji schematu):
/// `kind` = `emoji` (klucz `_id`, wartość JSON emoji), `emoji-sync` (klucz `cursor`: czas serwera
/// w ms; klucz `checked`: czas urządzenia ostatniego pobrania w ms) i `emoji-recent` (klucz
/// `list`, lista kodów).
extension CustomEmojiStore on LocalStore {
  static const _emoji = 'emoji';
  static const _sync = 'emoji-sync';
  static const _recent = 'emoji-recent';

  Future<StoredCustomEmoji> readCustomEmoji() async {
    final rows = await (db.select(
      db.serverCache,
    )..where((r) => r.kind.isIn([_emoji, _sync]))).get();
    final emojis = <CustomEmoji>[];
    DateTime? syncedUntil;
    DateTime? checkedAt;
    for (final row in rows) {
      final Object? value;
      try {
        value = jsonDecode(row.value);
      } on FormatException {
        continue;
      }
      if (row.kind == _sync && value is int) {
        final time = DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
        if (row.id == 'checked') {
          checkedAt = time;
        } else {
          syncedUntil = time;
        }
      } else if (row.kind == _emoji && value is Json) {
        final emoji = CustomEmoji.fromJson(value);
        if (emoji != null) emojis.add(emoji);
      }
    }
    return (emojis: emojis, syncedUntil: syncedUntil, checkedAt: checkedAt);
  }

  /// Nakłada zmiany. [replaceAll] usuwa najpierw wszystkie zapamiętane (pełna lista z serwera).
  Future<void> applyCustomEmoji({
    List<CustomEmoji> updated = const [],
    List<String> removedIds = const [],
    bool replaceAll = false,
    DateTime? syncedUntil,
    DateTime? checkedAt,
  }) async {
    if (isWiped) return;
    await db.transaction(() async {
      if (replaceAll) {
        await (db.delete(
          db.serverCache,
        )..where((r) => r.kind.equals(_emoji))).go();
      } else if (removedIds.isNotEmpty) {
        await (db.delete(
          db.serverCache,
        )..where((r) => r.kind.equals(_emoji) & r.id.isIn(removedIds))).go();
      }
      await db.batch((batch) {
        batch.insertAllOnConflictUpdate(db.serverCache, [
          for (final emoji in updated)
            ServerCacheCompanion.insert(
              kind: _emoji,
              id: emoji.id,
              value: jsonEncode(emoji.toJson()),
            ),
          if (syncedUntil != null)
            ServerCacheCompanion.insert(
              kind: _sync,
              id: 'cursor',
              value: jsonEncode(syncedUntil.millisecondsSinceEpoch),
            ),
          if (checkedAt != null)
            ServerCacheCompanion.insert(
              kind: _sync,
              id: 'checked',
              value: jsonEncode(checkedAt.millisecondsSinceEpoch),
            ),
        ]);
      });
    });
  }

  Future<List<String>> readRecentEmoji() async {
    final row =
        await (db.select(db.serverCache)
              ..where((r) => r.kind.equals(_recent) & r.id.equals('list')))
            .getSingleOrNull();
    if (row == null) return const [];
    try {
      return switch (jsonDecode(row.value)) {
        final List<Object?> list => list.whereType<String>().toList(),
        _ => const [],
      };
    } on FormatException {
      return const [];
    }
  }

  Future<void> saveRecentEmoji(List<String> codes) async {
    if (isWiped) return;
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: _recent,
            id: 'list',
            value: jsonEncode(codes),
          ),
        );
  }
}
