import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/video_conf/video_conf_cubit.dart';
import 'package:rc_core/rc_core.dart';

/// Przycisk rozmowy wideo w nagłówku pokoju.
enum VideoCallAction {
  allowed,

  /// Widoczny, ale nieaktywny: pokój tylko do odczytu albo zarchiwizowany.
  unavailable,
}

/// Przycisk rozmowy jak `useVideoCallRoomAction` web: wymaga dostawcy rozmów, rozmów
/// włączonych dla rodzaju pokoju, uprawnienia `call-management` w pokoju, braku
/// wyciszenia i drugiej osoby (nie rozmowa z samym sobą). Null chowa przycisk.
VideoCallAction? videoCallAction(VideoConfState state, RoomRules rules) {
  final entry = rules.entry;
  if (!state.available || entry == null) return null;
  if (!_enabledFor(entry, state.settings)) return null;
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

/// Rozmowy w rodzaju pokoju (grupa pokoju jak `getRoomGroup` web): serwer ich nie
/// sprawdza, ukrywa je klient. Bez licencji ustawień nie ma, więc domyślnie włączone.
bool _enabledFor(RoomEntry entry, ServerSettings settings) {
  bool on(String id) => settings.flag(id, orElse: true);
  if (entry.room?.teamMain ?? false) return on('VideoConf_Enable_Teams');
  return switch (entry.type) {
    RoomType.direct => on('VideoConf_Enable_DMs'),
    RoomType.privateGroup => on('VideoConf_Enable_Groups'),
    RoomType.omnichannel =>
      settings.text('Omnichannel_call_provider', orElse: 'default-provider') ==
          'default-provider',
    _ => on('VideoConf_Enable_Channels'),
  };
}
