import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Sekcja listy pokoi: rodzaj i pokoje w kolejności wyświetlania.
@immutable
final class RoomSection {
  const RoomSection(this.kind, this.rooms);

  final RoomSectionKind kind;
  final List<RoomEntry> rooms;

  @override
  bool operator ==(Object other) =>
      other is RoomSection &&
      other.kind == kind &&
      listEquals(other.rooms, rooms);

  @override
  int get hashCode => Object.hash(kind, Object.hashAll(rooms));

  @override
  String toString() =>
      'RoomSection(${kind.name}: ${rooms.map((e) => e.rid).join(', ')})';
}

const _defaultSections = [
  RoomSectionKind.unread,
  RoomSectionKind.favorites,
  RoomSectionKind.teams,
  RoomSectionKind.discussions,
  RoomSectionKind.channels,
  RoomSectionKind.directMessages,
  RoomSectionKind.conversations,
];

/// Jak lista pokoi ma być ułożona: preferencje użytkownika i ustawienia serwera.
@immutable
final class RoomListOrder {
  const RoomListOrder({
    this.sortBy = RoomSortBy.activity,
    this.groupByType = true,
    this.showUnread = false,
    this.showFavorites = true,
    this.sectionsOrder = _defaultSections,
    this.useRealName = false,
    this.discussionsEnabled = true,
  });

  /// Z preferencji (`sidebar*`) i ustawień serwera (`UI_Use_Real_Name`,
  /// `Favorite_Rooms`, `Discussion_enabled`).
  factory RoomListOrder.from(
    UserPreferences preferences,
    ServerSettings settings,
  ) => RoomListOrder(
    sortBy: preferences.sortBy,
    groupByType: preferences.groupByType,
    showUnread: preferences.showUnread,
    showFavorites:
        preferences.showFavorites &&
        settings.flag('Favorite_Rooms', orElse: true),
    sectionsOrder: preferences.sectionsOrder,
    useRealName: settings.useRealName,
    discussionsEnabled: settings.flag('Discussion_enabled', orElse: true),
  );

  final RoomSortBy sortBy;

  /// Osobne sekcje zespołów, dyskusji, kanałów i rozmów bezpośrednich; bez tego jedna sekcja
  /// „Rozmowy”.
  final bool groupByType;

  /// Nieprzeczytane w osobnej sekcji na górze.
  final bool showUnread;

  /// Ulubione w osobnej sekcji.
  final bool showFavorites;

  /// Kolejność sekcji; [RoomSectionKind.invites] i tak jest zawsze pierwsza.
  final List<RoomSectionKind> sectionsOrder;
  final bool useRealName;
  final bool discussionsEnabled;

  @override
  bool operator ==(Object other) =>
      other is RoomListOrder &&
      other.sortBy == sortBy &&
      other.groupByType == groupByType &&
      other.showUnread == showUnread &&
      other.showFavorites == showFavorites &&
      listEquals(other.sectionsOrder, sectionsOrder) &&
      other.useRealName == useRealName &&
      other.discussionsEnabled == discussionsEnabled;

  @override
  int get hashCode => Object.hash(
    sortBy,
    groupByType,
    showUnread,
    showFavorites,
    Object.hashAll(sectionsOrder),
    useRealName,
    discussionsEnabled,
  );
}

/// Pokoje posortowane jak w oryginale: od ostatniej aktywności ([RoomEntry.activityAt])
/// albo alfabetycznie po nazwie wyświetlanej bez wielkości liter. Remis rozstrzyga `rid`,
/// więc kolejność jest zawsze ta sama.
List<RoomEntry> sortRooms(
  Iterable<RoomEntry> rooms, {
  required RoomSortBy sortBy,
  bool useRealName = false,
}) {
  final keyed = [
    for (final room in rooms)
      (
        room: room,
        name: sortBy == RoomSortBy.alphabetical
            ? room.title(useRealName: useRealName).toLowerCase()
            : '',
      ),
  ];
  keyed.sort((a, b) {
    final primary = switch (sortBy) {
      RoomSortBy.activity => b.room.activityAt.compareTo(a.room.activityAt),
      RoomSortBy.alphabetical => a.name.compareTo(b.name),
    };
    return primary != 0 ? primary : a.room.rid.compareTo(b.room.rid);
  });
  return [for (final item in keyed) item.room];
}

/// Nieprzeczytany w sensie sekcji „Nieprzeczytane”: alert, licznik albo nieprzeczytane wątki,
/// chyba że użytkownik ukrył stan nieprzeczytania w tym pokoju (jak `isUnreadRoom` w kliencie
/// web).
bool _unreadForSection(RoomEntry room) =>
    !room.subscription.hideUnreadStatus &&
    (room.subscription.alert ||
        room.subscription.unread > 0 ||
        room.subscription.unreadThreads.isNotEmpty);

/// Sekcja, do której trafia pokój: zaproszenia, potem pierwsza pasująca z kolejności
/// oryginału (nieprzeczytane, ulubione, zespoły, dyskusje, kanały, rozmowy bezpośrednie,
/// pozostałe).
///
/// Web 9.1.2 nie ma osobnej sekcji zaproszeń (zaproszenie ma `unread: 1`, więc trafia do
/// „Nieprzeczytanych”, jeśli są włączone). Osobna sekcja na górze nie pozwala przeoczyć
/// zaproszenia, które czeka na decyzję. Nieznany status subskrypcji nic nie zmienia.
RoomSectionKind sectionOf(RoomEntry room, RoomListOrder order) {
  if (room.subscription.isInvite) return RoomSectionKind.invites;
  if (order.showUnread && _unreadForSection(room)) {
    return RoomSectionKind.unread;
  }
  if (order.showFavorites && room.subscription.favorite) {
    return RoomSectionKind.favorites;
  }
  if (!order.groupByType) return RoomSectionKind.conversations;
  final value = room.room;
  if (value?.teamMain ?? false) return RoomSectionKind.teams;
  if (order.discussionsEnabled && value?.parentRoomId != null) {
    return RoomSectionKind.discussions;
  }
  return switch (room.type) {
    RoomType.channel || RoomType.privateGroup => RoomSectionKind.channels,
    RoomType.direct => RoomSectionKind.directMessages,
    _ => RoomSectionKind.conversations,
  };
}

/// Lista pokoi podzielona na sekcje w kolejności [RoomListOrder.sectionsOrder], każda
/// posortowana według [RoomListOrder.sortBy]. Puste sekcje są pomijane.
///
/// Bez grupowania według typu wszystko poza nieprzeczytanymi i ulubionymi trafia do
/// [RoomSectionKind.conversations]. Z grupowaniem pokoje, które nie pasują do żadnego typu
/// (np. omnichannel), też tam trafiają. Zarchiwizowanych nie ma na liście (jak w web: są
/// w katalogu i wyszukiwaniu).
List<RoomSection> groupRooms(Iterable<RoomEntry> rooms, RoomListOrder order) {
  final buckets = <RoomSectionKind, List<RoomEntry>>{};
  for (final room in rooms) {
    if (room.subscription.archived) continue;
    (buckets[sectionOf(room, order)] ??= []).add(room);
  }
  return [
    for (final kind in [
      RoomSectionKind.invites,
      ...order.sectionsOrder.where((k) => k != RoomSectionKind.invites),
    ])
      if (buckets[kind] case final list? when list.isNotEmpty)
        RoomSection(
          kind,
          sortRooms(list, sortBy: order.sortBy, useRealName: order.useRealName),
        ),
  ];
}
