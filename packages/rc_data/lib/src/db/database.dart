import 'package:drift/drift.dart';
import 'package:rc_data/src/db/database.steps.dart';
import 'package:rc_data/src/db/tables.dart';

part 'database.g.dart';

/// Kroki migracji: klucz to wersja docelowa. Krok `n` przenosi bazę z wersji `n - 1` do `n`.
///
/// Przy zmianie schematu: zwiększ [RcDatabase.schemaVersion], uruchom
/// `dart run drift_dev make-migrations` (zrzut do `drift_schemas/rc_data/`, wersje schematu w
/// `database.steps.dart`, pomocnicze schematy testu w `test/drift/`) i dopisz tu krok na
/// schemacie danej wersji (`SchemaN`), nie na bieżących tabelach.
final Map<int, Future<void> Function(Migrator m, RcDatabase db)>
migrationSteps = {
  // Wersja 2: zapamiętane ustawienia serwera i uprawnienia (praca bez sieci).
  2: (m, db) => m.createTable(Schema2(database: db).serverCache),
};

/// Lokalna baza jednego konta.
@DriftDatabase(
  tables: [
    Rooms,
    Subscriptions,
    Messages,
    Tombstones,
    RoomSyncStates,
    SyncMarks,
    ServerCache,
  ],
)
class RcDatabase extends _$RcDatabase {
  RcDatabase(super.executor);

  static const currentSchemaVersion = 2;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      for (var version = from + 1; version <= to; version++) {
        final step = migrationSteps[version];
        if (step == null) {
          throw StateError('Brak migracji bazy do wersji $version');
        }
        await step(m, this);
      }
    },
  );

  /// Usuwa wszystkie dane konta.
  Future<void> deleteEverything() => transaction(() async {
    for (final table in allTables) {
      await delete(table).go();
    }
  });
}
