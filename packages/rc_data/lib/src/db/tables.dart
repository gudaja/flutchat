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
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get rid => text()();
  IntColumn get ts => integer()();
  IntColumn get updatedAt => integer().nullable()();
  TextColumn get threadId => text().nullable()();
  BoolColumn get showInChannel => boolean()();

  /// Indeks `DeliveryStatus`: 0 wysłana, 1 wysyłana, 2 nieudana.
  IntColumn get delivery => integer()();

  /// Cała `Message` jako JSON (bez `delivery`, które jest kolumną).
  TextColumn get json => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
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
