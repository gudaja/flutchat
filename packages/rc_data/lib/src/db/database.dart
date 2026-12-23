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
  // Wersja 4: lokalne archiwum (ARC-01) i szukanie lokalne (SRCH-06). Indeks istniejących
  // wiadomości buduje się potem porcjami w tle (znacznik [searchBuildMark]). Krok jest
  // powtarzalny jak krok 3.
  4: (m, db) async {
    final schema = Schema4(database: db);
    if (!await _exists(m, 'pragma_table_info(?) WHERE name = ?', [
      'messages',
      'archived_at',
    ])) {
      await m.addColumn(schema.messages, schema.messages.archivedAt);
    }
    for (final entity in [
      schema.searchDocs,
      schema.searchDocsMessage,
      schema.searchDocsRoom,
      schema.searchDocsAuthor,
      schema.messageFts,
      schema.searchDocsInsert,
      schema.searchDocsDelete,
      schema.searchDocsUpdate,
      schema.messagesUnindex,
    ]) {
      if (!await _exists(m, 'sqlite_master WHERE name = ?', [
        entity.entityName,
      ])) {
        await m.create(entity);
      }
    }
    await m.database.customStatement(
      'INSERT OR IGNORE INTO server_cache (kind, id, value) VALUES (?, ?, ?)',
      [searchBuildMark.kind, searchBuildMark.id, '""'],
    );
  },
};

/// Wpis `server_cache` obecny, dopóki budowa indeksu szukania dla wiadomości zapisanych przed
/// wersją 4 trwa; wartość to JSON z `_id` ostatniej zaindeksowanej (pusty napis na początku).
const searchBuildMark = (kind: 'search', id: 'build');

/// Wpis `server_cache` obecny, dopóki czyszczenie pliku bazy sprzed włączenia bezpiecznego
/// usuwania (ARC-05) trwa: indeks szukania bez wpisów usuniętych dokumentów i wolne strony
/// bez treści usuniętych wierszy.
const searchScrubMark = (kind: 'search', id: 'scrub');

/// Wpis `server_cache` obecny, gdy indeks szukania ma znaczniki usunięcia po usunięciu
/// wielu dokumentów naraz (`LocalStore.unindexManyFrom`): stare wpisy usunie scalenie
/// indeksu w tle. Wartość odróżnia kolejne takie usunięcia.
const searchMergeMark = (kind: 'search', id: 'merge');

Future<bool> _exists(Migrator m, String from, List<Object> args) async =>
    (await m.database
            .customSelect(
              'SELECT 1 FROM $from',
              variables: [for (final arg in args) Variable(arg)],
            )
            .get())
        .isNotEmpty;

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
    SearchDocs,
  ],
  include: {'search.drift'},
)
class RcDatabase extends _$RcDatabase {
  RcDatabase(super.executor);

  static const currentSchemaVersion = 4;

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
    beforeOpen: (details) async {
      // Usunięte wiersze (np. ręcznie usunięte albo odszyfrowane wiadomości) są zerowane
      // w pliku. FAST zostawiłoby je na stronach zwolnionych w całości (lista wolnych
      // stron), a te zwalnia każde większe usunięcie, np. czyszczenie pokoju.
      await customStatement('PRAGMA secure_delete = ON');
      if (details.versionNow < 4) return;
      // Indeks pełnotekstowy usuwa wpisy usuniętych dokumentów zamiast dopisywać znaczniki
      // usunięcia (stare wpisy zostawałyby w pliku do scalenia segmentów).
      final secure = await customSelect(
        "SELECT 1 FROM message_fts_config WHERE k = 'secure-delete' AND v = 1",
      ).get();
      if (secure.isNotEmpty) return;
      if (!details.wasCreated) {
        // Baza sprzed tej zmiany: stare wpisy indeksu i wolne strony czyści raz w tle
        // szukanie lokalne.
        await customStatement(
          'INSERT OR IGNORE INTO server_cache (kind, id, value) '
          'VALUES (?, ?, ?)',
          [searchScrubMark.kind, searchScrubMark.id, '""'],
        );
      }
      await customStatement(
        "INSERT INTO message_fts (message_fts, rank) VALUES ('secure-delete', 1)",
      );
    },
  );

  /// Usuwa wszystkie dane konta, także z wolnych stron pliku: bez tego treść usuniętych
  /// wierszy (np. odszyfrowanych wiadomości) zostaje na dysku po wylogowaniu.
  Future<void> deleteEverything() async {
    await customStatement('PRAGMA secure_delete = ON');
    await transaction(() async {
      // Indeks szukania czyści się jednym poleceniem; bez wyzwalaczy usuwanie wiadomości
      // nie przetwarza tekstu każdej z nich (wyzwalacze wracają w tej samej transakcji).
      final triggers = [messagesUnindex, searchDocsDelete];
      for (final trigger in triggers) {
        await customStatement('DROP TRIGGER IF EXISTS ${trigger.entityName}');
      }
      await customStatement(
        "INSERT INTO message_fts (message_fts) VALUES ('delete-all')",
      );
      for (final table in allTables) {
        if (table != messageFts) await delete(table).go();
      }
      final migrator = createMigrator();
      for (final trigger in triggers) {
        await migrator.create(trigger);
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
