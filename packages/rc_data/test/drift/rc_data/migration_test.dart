import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:test/test.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;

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
}
