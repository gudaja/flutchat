import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:rc_core/rc_core.dart' show E2eMessageState;
import 'package:rc_data/src/db/database.dart';
import 'package:test/test.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;

/// Migracje bazy konta na zrzutach schematu z `drift_schemas/rc_data/`
/// (`dart run drift_dev make-migrations` odtwarza katalog `generated/`).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  group('schemat po migracji jest taki jak w nowej bazie', () {
    const versions = GeneratedHelper.versions;
    for (final (i, from) in versions.indexed) {
      for (final to in versions.skip(i + 1)) {
        test('z $from do $to', () async {
          final schema = await verifier.schemaAt(from);
          final db = RcDatabase(schema.newConnection());
          await verifier.migrateAndValidate(db, to);
          await db.close();
        });
      }
    }
  });

  test(
    'powrót do starszej wersji i ponowna aktualizacja: baza się otwiera, '
    'szyfrogramy zapisane przez starszą wersję czekają na ponowienie',
    () async {
      // Starsza wersja otwiera bazę 3: drift tylko obniża `user_version`, nowe kolumny
      // i indeks zostają, a jej zapisy nie zmieniają kolumny `e2e`.
      final schema = await verifier.schemaAt(3);
      schema.rawDatabase
        ..execute(
          'INSERT INTO messages (id, rid, ts, show_in_channel, delivery, json, e2e) '
          "VALUES ('M1', 'R1', 1, 0, 0, "
          """'{"_id":"M1","rid":"R1","msg":"","t":"e2e"}', """
          '${E2eMessageState.encrypted.index})',
        )
        ..execute('PRAGMA user_version = 2');
      final db = RcDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 3);
      final row = await db.select(db.messages).getSingle();
      expect(row.e2e, E2eMessageState.notReady.index);
      await db.close();
    },
  );

  test('migracja do 3 przerwana w połowie: następne otwarcie ją kończy', () async {
    // Drift nie zamyka migracji w transakcji, a numer wersji zapisuje na końcu.
    final schema = await verifier.schemaAt(2);
    schema.rawDatabase.execute(
      'ALTER TABLE "messages" ADD COLUMN "e2e" INTEGER NULL',
    );
    final db = RcDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 3);
    await db.close();
  });

  test('z 1 do 2: dane konta zostają, pamięć serwera jest pusta', () async {
    const roomJson = '{"_id":"R1","t":"c","name":"ogolny"}';
    const subJson = '{"_id":"S1","rid":"R1","t":"c","name":"ogolny"}';
    const messageJson = '{"_id":"M1","rid":"R1","msg":"cześć"}';

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: RcDatabase.new,
      createItems: (batch, old) {
        batch
          ..insert(
            old.rooms,
            const v1.RoomsData(
              id: 'R1',
              updatedAt: 10,
              lastMessageAt: 20,
              json: roomJson,
            ),
          )
          ..insert(
            old.subscriptions,
            const v1.SubscriptionsData(
              id: 'S1',
              rid: 'R1',
              open: 1,
              favorite: 0,
              updatedAt: 11,
              json: subJson,
            ),
          )
          ..insert(
            old.messages,
            const v1.MessagesData(
              id: 'M1',
              rid: 'R1',
              ts: 20,
              updatedAt: 21,
              showInChannel: 0,
              delivery: 2,
              json: messageJson,
            ),
          )
          ..insert(
            old.tombstones,
            const v1.TombstonesData(id: 'M0', rid: 'R1', deletedAt: 15),
          )
          ..insert(
            old.roomSyncStates,
            const v1.RoomSyncStatesData(
              rid: 'R1',
              updatedCursor: 21,
              deletedCursor: 15,
              olderCursor: '19',
              hasOlder: 1,
            ),
          )
          ..insert(
            old.syncMarks,
            const v1.SyncMarksData(key: 'subscriptions', value: 11),
          );
      },
      validateItems: (db) async {
        expect(await db.select(db.rooms).get(), const [
          v2.RoomsData(
            id: 'R1',
            updatedAt: 10,
            lastMessageAt: 20,
            json: roomJson,
          ),
        ]);
        expect(await db.select(db.subscriptions).get(), const [
          v2.SubscriptionsData(
            id: 'S1',
            rid: 'R1',
            open: 1,
            favorite: 0,
            updatedAt: 11,
            json: subJson,
          ),
        ]);
        expect(await db.select(db.messages).get(), const [
          v2.MessagesData(
            id: 'M1',
            rid: 'R1',
            ts: 20,
            updatedAt: 21,
            showInChannel: 0,
            delivery: 2,
            json: messageJson,
          ),
        ]);
        expect(await db.select(db.tombstones).get(), const [
          v2.TombstonesData(id: 'M0', rid: 'R1', deletedAt: 15),
        ]);
        expect(await db.select(db.roomSyncStates).get(), const [
          v2.RoomSyncStatesData(
            rid: 'R1',
            updatedCursor: 21,
            deletedCursor: 15,
            olderCursor: '19',
            hasOlder: 1,
          ),
        ]);
        expect(await db.select(db.syncMarks).get(), const [
          v2.SyncMarksData(key: 'subscriptions', value: 11),
        ]);
        expect(await db.select(db.serverCache).get(), isEmpty);

        // Nowa tabela działa po migracji.
        await db
            .into(db.serverCache)
            .insert(
              const v2.ServerCacheData(
                kind: 'setting',
                id: 'Site_Name',
                value: '"Firma"',
              ),
            );
        expect(await db.select(db.serverCache).get(), hasLength(1));
      },
    );
  });
  test('z 2 do 3: dane zostają, stare szyfrogramy do ponowienia, pokoje i '
      'subskrypcje do pobrania od nowa', () async {
    // Pola E2EE pokoi i subskrypcji (klucz pokoju, `E2EKey`) nie były dotąd zapisywane:
    // pełne pobranie po migracji je uzupełnia.
    const roomJson =
        '{"_id":"R1","t":"p","name":"tajny","encrypted":true,'
        '"lastMessage":{"_id":"M1","rid":"R1","msg":"","t":"e2e"}}';
    const plainRoomJson = '{"_id":"R2","t":"c","name":"jawny"}';
    const plainMessageJson = '{"_id":"M2","rid":"R2","msg":"jawna"}';
    const subJson = '{"_id":"S1","rid":"R1","t":"p","name":"tajny"}';
    const messageJson =
        '{"_id":"M1","rid":"R1","msg":"","t":"e2e","content":'
        '{"algorithm":"rc.v2.aes-sha2","kid":"k1","iv":"aXY=","ciphertext":"eA=="}}';

    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: RcDatabase.new,
      createItems: (batch, old) {
        batch
          ..insert(
            old.rooms,
            const v2.RoomsData(
              id: 'R1',
              updatedAt: 10,
              lastMessageAt: 20,
              json: roomJson,
            ),
          )
          ..insert(
            old.subscriptions,
            const v2.SubscriptionsData(
              id: 'S1',
              rid: 'R1',
              open: 1,
              favorite: 0,
              updatedAt: 11,
              json: subJson,
            ),
          )
          ..insert(
            old.messages,
            const v2.MessagesData(
              id: 'M1',
              rid: 'R1',
              ts: 20,
              updatedAt: 21,
              showInChannel: 0,
              delivery: 3,
              json: messageJson,
            ),
          )
          ..insert(
            old.rooms,
            const v2.RoomsData(id: 'R2', updatedAt: 5, json: plainRoomJson),
          )
          ..insert(
            old.messages,
            const v2.MessagesData(
              id: 'M2',
              rid: 'R2',
              ts: 5,
              showInChannel: 0,
              delivery: 0,
              json: plainMessageJson,
            ),
          )
          ..insert(
            old.syncMarks,
            const v2.SyncMarksData(key: 'subscriptions', value: 11),
          )
          ..insert(
            old.syncMarks,
            const v2.SyncMarksData(key: 'rooms', value: 10),
          )
          ..insert(
            old.syncMarks,
            const v2.SyncMarksData(key: 'room:R1', value: 21),
          )
          ..insert(
            old.serverCache,
            const v2.ServerCacheData(
              kind: 'setting',
              id: 'E2E_Enable',
              value: 'true',
            ),
          );
      },
      validateItems: (db) async {
        // Szyfrogram zapisany bez odszyfrowania czeka na ponowienie po starcie konta.
        final notReady = E2eMessageState.notReady.index;
        expect(await db.select(db.rooms).get(), [
          v3.RoomsData(
            id: 'R1',
            updatedAt: 10,
            lastMessageAt: 20,
            json: roomJson,
            lastMessageE2e: notReady,
          ),
          const v3.RoomsData(id: 'R2', updatedAt: 5, json: plainRoomJson),
        ]);
        expect(await db.select(db.subscriptions).get(), const [
          v3.SubscriptionsData(
            id: 'S1',
            rid: 'R1',
            open: 1,
            favorite: 0,
            updatedAt: 11,
            json: subJson,
          ),
        ]);
        expect(await db.select(db.messages).get(), [
          v3.MessagesData(
            id: 'M1',
            rid: 'R1',
            ts: 20,
            updatedAt: 21,
            showInChannel: 0,
            delivery: 3,
            json: messageJson,
            e2e: notReady,
          ),
          const v3.MessagesData(
            id: 'M2',
            rid: 'R2',
            ts: 5,
            showInChannel: 0,
            delivery: 0,
            json: plainMessageJson,
          ),
        ]);
        expect(await db.select(db.syncMarks).get(), const [
          v3.SyncMarksData(key: 'room:R1', value: 21),
        ]);
        expect(await db.select(db.serverCache).get(), hasLength(1));

        // Nowe kolumny działają.
        await (db.update(db.messages)..where((m) => m.id.equals('M1'))).write(
          const v3.MessagesCompanion(e2e: Value(1), sendBlock: Value(2)),
        );
        final row = await (db.select(
          db.messages,
        )..where((m) => m.id.equals('M1'))).getSingle();
        expect((row.e2e, row.sendBlock), (1, 2));
      },
    );
  });

  test(
    'z 3 do 4: dane zostają, wiadomości bez archiwum, indeks szukania czeka na '
    'budowę w tle i działa dla nowych zapisów',
    () async {
      const messageJson = '{"_id":"M1","rid":"R1","msg":"Zażółć gęślą jaźń"}';
      await verifier.testWithDataIntegrity(
        oldVersion: 3,
        newVersion: 4,
        createOld: v3.DatabaseAtV3.new,
        createNew: v4.DatabaseAtV4.new,
        openTestedDatabase: RcDatabase.new,
        createItems: (batch, old) {
          batch
            ..insert(
              old.messages,
              const v3.MessagesData(
                id: 'M1',
                rid: 'R1',
                ts: 20,
                updatedAt: 21,
                showInChannel: 0,
                delivery: 0,
                json: messageJson,
              ),
            )
            ..insert(
              old.serverCache,
              const v3.ServerCacheData(kind: 'draft', id: 'R1', value: '{}'),
            );
        },
        validateItems: (db) async {
          expect(await db.select(db.messages).get(), const [
            v4.MessagesData(
              id: 'M1',
              rid: 'R1',
              ts: 20,
              updatedAt: 21,
              showInChannel: 0,
              delivery: 0,
              json: messageJson,
            ),
          ]);
          expect(await db.select(db.searchDocs).get(), isEmpty);
          expect(await db.select(db.serverCache).get(), const [
            v4.ServerCacheData(kind: 'draft', id: 'R1', value: '{}'),
            v4.ServerCacheData(kind: 'search', id: 'build', value: '""'),
            // Jednorazowe czyszczenie pliku sprzed bezpiecznego usuwania (ARC-05).
            v4.ServerCacheData(kind: 'search', id: 'scrub', value: '""'),
          ]);

          // Indeks i wyzwalacze działają po migracji.
          await db.customStatement(
            'INSERT INTO search_docs (docid, message_id, rid, author_id, flags, body) '
            "VALUES (20480, 'M1', 'R1', 'U1', 0, 'zazolc gesla jazn')",
          );
          Future<List<int>> match(String query) async => [
            for (final row
                in await db
                    .customSelect(
                      'SELECT rowid FROM message_fts WHERE message_fts MATCH ?',
                      variables: [Variable(query)],
                    )
                    .get())
              row.read<int>('rowid'),
          ];
          expect(await match('"zolc"'), [20480]);
          await db.customStatement("DELETE FROM messages WHERE id = 'M1'");
          expect(await db.select(db.searchDocs).get(), isEmpty);
          expect(await match('"zolc"'), isEmpty);
        },
      );
    },
  );

  test(
    'migracja do 4 przerwana w połowie: następne otwarcie ją kończy',
    () async {
      final schema = await verifier.schemaAt(3);
      schema.rawDatabase
        ..execute(
          'ALTER TABLE "messages" ADD COLUMN "archived_at" INTEGER NULL',
        )
        ..execute(
          'CREATE TABLE "search_docs" ("docid" INTEGER NOT NULL, '
          '"message_id" TEXT NOT NULL, "rid" TEXT NOT NULL, "author_id" TEXT NOT NULL, '
          '"flags" INTEGER NOT NULL, "body" TEXT NOT NULL, PRIMARY KEY ("docid"))',
        );
      final db = RcDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 4);
      await db.close();
    },
  );
}
