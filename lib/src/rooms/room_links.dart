import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Rodzaje adresów pokoi klienta web: `/channel/<nazwa>`, `/group/<nazwa>`,
/// `/direct/<rid albo login>`.
enum RoomLinkKind { channel, group, direct }

/// Adres w aplikacji dla linku web do pokoju (SYS-06), z `?msg=` do wiadomości. Pokój
/// szukamy na liście konta po nazwie albo `rid`; rozmowę bezpośrednią z loginem, której
/// jeszcze nie ma, otwiera serwer, a pokój spoza listy znajduje wyszukiwarka serwera (ekran
/// pokoju pokaże wtedy podgląd z „Dołącz”). Nieznany pokój: lista pokoi.
Future<String> resolveRoomLink(
  Account account,
  RoomLinkKind kind,
  String name, {
  String? messageId,
}) async {
  final rid = await _find(account, kind, name);
  if (rid == null) return Routes.rooms;
  final path = Routes.room(rid);
  return messageId == null || messageId.isEmpty
      ? path
      : Uri(
          path: path,
          queryParameters: {Routes.messageParam: messageId},
        ).toString();
}

Future<String?> _find(Account account, RoomLinkKind kind, String name) async {
  final List<RoomEntry> rooms;
  try {
    rooms = await account.data.rooms.watchRooms().first;
  } on Object catch (error) {
    debugPrint('Link do pokoju: ${error.runtimeType}');
    return null;
  }
  bool typeMatches(RoomType type) => switch (kind) {
    RoomLinkKind.channel => type == RoomType.channel,
    RoomLinkKind.group => type == RoomType.privateGroup,
    RoomLinkKind.direct => type == RoomType.direct,
  };
  final byRid = rooms.where((e) => e.rid == name).firstOrNull;
  if (byRid != null) return byRid.rid;
  final byName = rooms
      .where((e) => typeMatches(e.type) && e.subscription.name == name)
      .firstOrNull;
  if (byName != null) return byName.rid;
  try {
    if (kind == RoomLinkKind.direct) {
      return await account.data.rooms.openDirectMessage([name]);
    }
    final found = await account.api.spotlight(name);
    return found.rooms
        .where((r) => r.name == name && typeMatches(r.type))
        .firstOrNull
        ?.id;
  } on RcException catch (error) {
    debugPrint('Link do pokoju: ${error.runtimeType}');
    return null;
  }
}
