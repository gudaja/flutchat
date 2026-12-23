import 'dart:async';

import 'package:rc_core/rc_core.dart';

/// [RcRoomModerationApi] w pamięci: role i profile ustawia test, wywołania są zapisywane,
/// [errors] (klucz: nazwa metody) rzucają raz, [gates] wstrzymują odpowiedź.
class FakeModerationApi implements RcRoomModerationApi {
  final calls = <String>[];
  final errors = <String, RcException>{};
  final gates = <String, Completer<void>>{};
  final roles = <String, List<RoomRoleHolder>>{};
  final users = <String, UserInfo>{};
  final teamRoomLists = <String, List<TeamRoom>>{};

  Future<void> _call(String method, String args) async {
    calls.add('$method $args'.trim());
    await gates[method]?.future;
    if (errors.remove(method) case final RcException error) throw error;
  }

  @override
  Future<List<RoomRoleHolder>> roomRoles(String rid) async {
    await _call('roomRoles', rid);
    return roles[rid] ?? const [];
  }

  @override
  Future<UserInfo> userInfo({String? userId, String? username}) async {
    await _call('userInfo', userId ?? username ?? '');
    final info = users.values
        .where((u) => u.id == userId || u.user.username == username)
        .firstOrNull;
    if (info == null) {
      throw const RcApiException(
        'Nie ma użytkownika',
        code: 'error-invalid-user',
      );
    }
    return info;
  }

  @override
  Future<void> setMuted(String rid, String userId, {required bool muted}) =>
      _call('setMuted', '$rid $userId $muted');

  @override
  Future<void> setBanned(String rid, String userId, {required bool banned}) =>
      _call('setBanned', '$rid $userId $banned');

  @override
  Future<void> setIgnored(String rid, String userId, {required bool ignored}) =>
      _call('setIgnored', '$rid $userId $ignored');

  @override
  Future<void> setBlocked(String rid, {required bool blocked}) =>
      _call('setBlocked', '$rid $blocked');

  @override
  Future<void> reportUser(String userId, String description) =>
      _call('reportUser', '$userId $description');

  @override
  Future<void> setArchived(String rid, {required bool archived}) =>
      _call('setArchived', '$rid $archived');

  @override
  Future<void> deleteRoom(String rid, {String? teamId}) =>
      _call('deleteRoom', '$rid ${teamId ?? ''}');

  @override
  Future<({List<TeamRoom> rooms, int total})> teamRooms(
    String teamId, {
    String filter = '',
    int offset = 0,
    int count = 50,
  }) async {
    await _call('teamRooms', '$teamId $offset');
    final all = teamRoomLists[teamId] ?? const [];
    return (rooms: all.skip(offset).take(count).toList(), total: all.length);
  }
}
