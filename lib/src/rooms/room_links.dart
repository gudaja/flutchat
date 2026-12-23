import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/first_sync/first_sync_gate.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Rodzaj pokoju w ścieżce linku: `channel`, `group`, `direct` i `live` (omnichannel).
/// Wspólny dla adresów klienta web (`/channel/<nazwa>`, SYS-06) i linków systemowych
/// (`rocketchat://room?path=…`, SYS-04).
enum RoomLinkKind { channel, group, direct, live }

/// Najdłużej czekamy na listę pokoi konta przy linku z nazwą pokoju. Lista przychodzi dopiero
/// po pierwszej synchronizacji, więc tyle, ile czeka na nią lista pokoi ([firstSyncTimeout]).
const roomListWait = firstSyncTimeout;

/// `rid` pokoju z linku `<kind>/<name>`; null, gdy konto go nie ma.
///
/// [name] to nazwa pokoju albo jego `rid` (klient web ma `direct/<rid>`, starsze linki
/// `direct/<login>`). Kanały i grupy prywatne mają wspólną przestrzeń nazw, więc typ z linku
/// tylko podpowiada: link `channel/` do kanału zamienionego na grupę prywatną dalej działa.
/// Rozmowę bezpośrednią z loginem, której nie ma na liście, otwiera (i w razie potrzeby
/// tworzy) serwer, jak klient web. Kanał spoza listy znajduje wyszukiwarka serwera: ekran
/// pokoju pokaże wtedy podgląd z „Dołącz”.
Future<String?> findLinkedRoom(
  Account account,
  RoomLinkKind? kind,
  String name, {
  Duration wait = roomListWait,
}) async {
  if (name.isEmpty) return null;
  var rooms = const <RoomEntry>[];
  try {
    rooms = await account.data.rooms.watchRooms().first.timeout(wait);
  } on Object catch (error) {
    // Bez listy rozmowę z loginem nadal może otworzyć serwer.
    debugPrint('Link do pokoju: ${error.runtimeType}');
  }
  bool fits(RoomType type) => switch (kind) {
    RoomLinkKind.direct => type == RoomType.direct,
    RoomLinkKind.live => type == RoomType.omnichannel,
    RoomLinkKind.channel ||
    RoomLinkKind.group ||
    null => type == RoomType.channel || type == RoomType.privateGroup,
  };
  final preferred = switch (kind) {
    RoomLinkKind.group => RoomType.privateGroup,
    RoomLinkKind.channel => RoomType.channel,
    _ => null,
  };
  final matches = [
    for (final entry in rooms)
      if (fits(entry.type) &&
          (entry.rid == name || entry.subscription.name == name))
        entry,
  ];
  final exact = matches.where(
    (entry) => entry.rid == name || entry.type == preferred,
  );
  final found = exact.firstOrNull ?? matches.firstOrNull;
  if (found != null) return found.rid;
  try {
    if (kind == RoomLinkKind.direct) {
      return await account.data.rooms.openDirectMessage([name]);
    }
    if (kind == RoomLinkKind.live) return null;
    final others = [
      for (final room in (await account.api.spotlight(name)).rooms)
        if (room.name == name && fits(room.type)) room,
    ];
    final other =
        others.where((room) => room.type == preferred).firstOrNull ??
        others.firstOrNull;
    return other?.id;
  } on RcException catch (error) {
    debugPrint('Link do pokoju: ${error.runtimeType}');
    return null;
  }
}

/// Adres w aplikacji dla pokoju [rid] z linku: panel wątku [threadId] i przejście do
/// wiadomości [messageId] (`?msg=`). Odpowiedź w wątku bez [threadId] rozpoznaje ekran pokoju.
String roomLinkLocation(String rid, {String? messageId, String? threadId}) {
  final path = threadId == null
      ? Routes.room(rid)
      : Routes.roomPanel(rid, RoomPanelIds.thread, threadId);
  return messageId == null || messageId.isEmpty
      ? path
      : Routes.withMessage(path, messageId);
}

/// Adres w aplikacji dla linku web do pokoju (SYS-06), z `?msg=` do wiadomości. Nieznany
/// pokój: komunikat jak `RoomNotFound` oryginału.
Future<String> resolveRoomLink(
  Account account,
  RoomLinkKind kind,
  String name, {
  String? messageId,
}) async {
  final rid = await findLinkedRoom(account, kind, name);
  return rid == null
      ? Routes.roomNotFound
      : roomLinkLocation(rid, messageId: messageId);
}
