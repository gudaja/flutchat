import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/video_conf/video_conf_cubit.dart';

/// Przycisk rozmowy wideo w nagłówku pokoju.
enum VideoCallAction {
  allowed,

  /// Widoczny, ale nieaktywny: pokój tylko do odczytu albo zarchiwizowany.
  unavailable,
}

/// Przycisk rozmowy jak `useVideoCallRoomAction` web: wymaga dostawcy rozmów,
/// uprawnienia `call-management` w pokoju, braku wyciszenia i drugiej osoby (nie rozmowa
/// z samym sobą). Null chowa przycisk.
VideoCallAction? videoCallAction(VideoConfState state, RoomRules rules) {
  final entry = rules.entry;
  if (!state.available || entry == null) return null;
  final room = entry.room;
  final muted = room?.muted.contains(rules.me.username) ?? false;
  final alone = room?.uids.length == 1;
  if (!rules.has('call-management') || muted || alone) return null;
  final readOnly =
      (room?.readOnly ?? false) && !rules.has(PermissionIds.postReadonly);
  final archived = (room?.archived ?? false) || entry.subscription.archived;
  return readOnly || archived
      ? VideoCallAction.unavailable
      : VideoCallAction.allowed;
}
