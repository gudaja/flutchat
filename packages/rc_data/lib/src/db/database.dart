import 'package:drift/drift.dart';
import 'package:rc_data/src/db/tables.dart';

part 'database.g.dart';

/// Kroki migracji: klucz to wersja docelowa. Krok `n` przenosi bazę z wersji `n - 1` do `n`.
///
/// Przy zmianie schematu: zwiększ [RcDatabase.schemaVersion], dopisz tu krok i zrzuć schemat
/// (`dart run drift_dev make-migrations` albo `schema dump` do `drift_schemas/`).
final Map<int, Future<void> Function(Migrator m, RcDatabase db)>
migrationSteps = {};

/// Lokalna baza jednego konta.
@DriftDatabase(
  tables: [
    Rooms,
    Subscriptions,
    Messages,
    Tombstones,
    RoomSyncStates,
    SyncMarks,
  ],
)
class RcDatabase extends _$RcDatabase {
  RcDatabase(super.executor);

  static const currentSchemaVersion = 1;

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
