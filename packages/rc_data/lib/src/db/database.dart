import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart' show E2eMessageState;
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
  // Wersja 3: szyfrowanie end-to-end. Stan E2EE wiadomości i ostatniej wiadomości pokoju,
  // powód blokady wysyłki. Pokoje i subskrypcje zapisane wcześniej nie mają pól E2EE
  // (`e2eKeyId`, `E2EKey`...), więc następna synchronizacja pobiera całe listy od nowa.
  // Szyfrogramy zapisane przez starszą wersję (bez odszyfrowania) dostają stan „E2EE nie
  // gotowe”, więc ponowienie po starcie konta je odszyfruje.
  //
  // Krok jest powtarzalny: starsza wersja aplikacji otwierająca tę bazę tylko obniża numer
  // wersji (drift), a kolumny i indeks zostają, więc ponowna aktualizacja ich nie dodaje.
  3: (m, db) async {
    final schema = Schema3(database: db);
    Future<bool> exists(String sql, List<Variable<Object>> args) async =>
        (await m.database.customSelect(sql, variables: args).get()).isNotEmpty;
    Future<void> addColumn(
      TableInfo<Table, Object?> table,
      GeneratedColumn<Object> column,
    ) async {
      if (!await exists('SELECT 1 FROM pragma_table_info(?) WHERE name = ?', [
        Variable(table.actualTableName),
        Variable(column.name),
      ])) {
        await m.addColumn(table, column);
      }
    }

    await addColumn(schema.messages, schema.messages.e2e);
    await addColumn(schema.messages, schema.messages.sendBlock);
    await addColumn(schema.rooms, schema.rooms.lastMessageE2e);
    if (!await exists(
      "SELECT 1 FROM sqlite_master WHERE type = 'index' AND name = ?",
      [const Variable('messages_e2e')],
    )) {
      await m.createIndex(schema.messagesE2e);
    }
    await m.database.customStatement(
      "DELETE FROM sync_marks WHERE key IN ('subscriptions', 'rooms')",
    );
    final notReady = E2eMessageState.notReady.index;
    await m.database.customStatement(
      'UPDATE messages SET e2e = $notReady '
      "WHERE json_extract(json, '\$.t') IN ('e2e', 'message_pinned_e2e')",
    );
    await m.database.customStatement(
      'UPDATE rooms SET last_message_e2e = $notReady '
      "WHERE json_extract(json, '\$.lastMessage.t') "
      "IN ('e2e', 'message_pinned_e2e')",
    );
  },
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

  static const currentSchemaVersion = 3;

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

  /// Usuwa wszystkie dane konta, także z wolnych stron pliku: bez tego treść usuniętych
  /// wierszy (np. odszyfrowanych wiadomości) zostaje na dysku po wylogowaniu.
  Future<void> deleteEverything() async {
    await customStatement('PRAGMA secure_delete = ON');
    await transaction(() async {
      for (final table in allTables) {
        await delete(table).go();
      }
    });
    try {
      // Zmniejsza plik; z innym otwartym połączeniem się nie uda, a dane są już wyzerowane.
      await customStatement('VACUUM');
    } on Object {
      // secure_delete wystarcza.
    }
  }
}
