import 'package:drift/drift.dart';

// Czasy są w milisekundach od epoki (UTC) i zawsze pochodzą z danych serwera,
// z wyjątkiem `ts` wiadomości wysyłanych (`delivery` różne od `sent`).

/// Pokoje z `rooms.get` i zdarzeń `rooms-changed`.
@DataClassName('RoomRow')
class Rooms extends Table {
  TextColumn get id => text()();
  IntColumn get updatedAt => integer().nullable()();
  IntColumn get lastMessageAt => integer().nullable()();

  /// Cały `Room` jako JSON.
  TextColumn get json => text()();

  /// Indeks `E2eMessageState` ostatniej wiadomości pokoju (`lastMessage`); null, gdy nie jest
  /// szyfrowana. Stan zna tylko klient, więc nie ma go w JSON-ie.
  IntColumn get lastMessageE2e => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Subskrypcje zalogowanego użytkownika. Klucz to id subskrypcji, a nie pokoju.
@DataClassName('SubscriptionRow')
@TableIndex(name: 'subscriptions_rid', columns: {#rid}, unique: true)
class Subscriptions extends Table {
  TextColumn get id => text()();
  TextColumn get rid => text()();
  BoolColumn get open => boolean()();
  BoolColumn get favorite => boolean()();
  IntColumn get updatedAt => integer().nullable()();

  /// Cała `Subscription` jako JSON.
  TextColumn get json => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Wiadomości wszystkich pokoi.
@DataClassName('MessageRow')
@TableIndex(name: 'messages_timeline', columns: {#rid, #ts, #id})
@TableIndex(name: 'messages_thread', columns: {#threadId, #ts})
@TableIndex(name: 'messages_delivery', columns: {#delivery})
// Tylko wiadomości szyfrowane (częściowy indeks): zwykłe nie kosztują nic przy zapisie.
@TableIndex.sql(
  'CREATE INDEX messages_e2e ON messages (e2e, rid) WHERE e2e IS NOT NULL',
)
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get rid => text()();
  IntColumn get ts => integer()();
  IntColumn get updatedAt => integer().nullable()();
  TextColumn get threadId => text().nullable()();
  BoolColumn get showInChannel => boolean()();

  /// Indeks `DeliveryStatus`: 0 wysłana, 1 wysyłana, 2 nieudana, 3 czeka na sieć.
  IntColumn get delivery => integer()();

  /// Cała `Message` jako JSON (bez `delivery`, `e2e` i `sendBlock`, które są kolumnami). Treść
  /// odszyfrowanej wiadomości E2EE jest tu jawna, jak każdej zwykłej wiadomości.
  TextColumn get json => text()();

  /// Indeks `E2eMessageState`; null dla zwykłej wiadomości. Nieodszyfrowana zostaje tu z
  /// szyfrogramem (`content` w JSON-ie) do ponowienia po otrzymaniu klucza.
  IntColumn get e2e => integer().nullable()();

  /// Indeks `E2eSendBlockReason` wiadomości, której nie da się wysłać zaszyfrowanej.
  IntColumn get sendBlock => integer().nullable()();

  /// Czas usunięcia z serwera wiadomości zachowanej przez lokalne archiwum (usunięta po
  /// terminie przechowywania); null dla wiadomości, która jest na serwerze.
  IntColumn get archivedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Dokumenty indeksu szukania (SRCH-06): jeden na wiadomość z serwera, którą da się szukać.
///
/// `docid` rośnie z czasem wiadomości (`ts * 1024 + kolejny`), więc indeks pełnotekstowy
/// (`message_fts`, ten sam `rowid`) zwraca trafienia od najnowszych bez sortowania.
@DataClassName('SearchDocRow')
@TableIndex(name: 'search_docs_message', columns: {#messageId}, unique: true)
@TableIndex(name: 'search_docs_room', columns: {#rid, #docid})
@TableIndex(name: 'search_docs_author', columns: {#authorId, #docid})
class SearchDocs extends Table {
  IntColumn get docid => integer()();
  TextColumn get messageId => text()();
  TextColumn get rid => text()();
  TextColumn get authorId => text()();

  /// Bity: 1 plik, 2 link, 4 przypięta.
  IntColumn get flags => integer()();

  /// Tekst, autor, nazwy plików i opisy załączników po ujednoliceniu (małe litery, bez
  /// ogonków). Treść odszyfrowanych wiadomości E2EE jest tu jawna, jak w `messages`.
  TextColumn get body => text()();

  @override
  Set<Column<Object>> get primaryKey => {docid};
}

/// Znaczniki usunięcia: wiadomość o tym id nie może wrócić przez spóźnione zdarzenie.
@DataClassName('TombstoneRow')
@TableIndex(name: 'tombstones_rid', columns: {#rid})
class Tombstones extends Table {
  TextColumn get id => text()();
  TextColumn get rid => text()();

  /// Czas usunięcia z serwera; brak, gdy usunięcie przyszło zdarzeniem bez czasu.
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Stan synchronizacji wiadomości pokoju i kursor historii.
@DataClassName('RoomSyncRow')
class RoomSyncStates extends Table {
  TextColumn get rid => text()();

  /// Największy `_updatedAt` z pełnego przejścia `chat.syncMessages type=UPDATED`.
  IntColumn get updatedCursor => integer().nullable()();

  /// Największy `_deletedAt` z pełnego przejścia `type=DELETED`.
  IntColumn get deletedCursor => integer().nullable()();

  /// Kursor starszej strony historii z serwera.
  TextColumn get olderCursor => text().nullable()();

  /// Fałsz, gdy pobrano już początek historii.
  BoolColumn get hasOlder => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {rid};
}

/// Znaczniki listy pokoi: klucz (np. `subscriptions`) i czas serwera w ms.
@DataClassName('SyncMarkRow')
class SyncMarks extends Table {
  TextColumn get key => text()();
  IntColumn get value => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Ostatnie znane dane serwera do pracy bez sieci: ustawienia publiczne (`kind` = `setting`)
/// i role uprawnień (`kind` = `permission`). Świeże dane z serwera zastępują je w całości.
@DataClassName('ServerCacheRow')
class ServerCache extends Table {
  TextColumn get kind => text()();
  TextColumn get id => text()();

  /// Wartość ustawienia albo lista ról jako JSON.
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {kind, id};
}
