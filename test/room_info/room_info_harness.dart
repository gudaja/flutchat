import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart' show testServerUrl;
import '../helpers/room_admin_fakes.dart' show defaultPermissions;
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

/// Uprawnienia domyślnego serwera z moderacją i zaproszeniami.
final roomInfoPermissions = {
  ...defaultPermissions.roles,
  'mute-user': {'admin', 'owner', 'moderator'},
  'ban-user': {'admin', 'owner', 'moderator'},
  'create-invite-links': {'admin', 'owner', 'moderator'},
  'delete-team': {'admin', 'owner'},
};

/// Zwykły użytkownik serwera (rola `user`), właściciel albo członek pokoju.
final roomInfoSession = Session(
  baseUrl: testServerUrl,
  userId: meId,
  authToken: 'tajny-token',
  me: const Me(id: meId, username: 'anna', name: 'Anna Nowak', roles: ['user']),
);

const bobMember = RoomMember(user: bob, status: UserPresence.online);

/// Kanał `r1` z tematem i opisem; bob jest członkiem z profilem w karcie osoby.
RoomPageDeps roomInfoDeps({
  List<String> roles = const ['owner'],
  String? announcement,
  bool team = false,
}) {
  final entry = roomEntry(roles: roles);
  final deps = RoomPageDeps(
    rooms: [
      entry.copyWith(
        room: entry.room!.copyWith(
          topic: 'Planowanie',
          description: 'Kanał zespołu',
          announcement: announcement,
          teamMain: team,
          teamId: team ? 't1' : null,
        ),
      ),
    ],
    messages: conversation(2),
    session: roomInfoSession,
  )..permissions = roomInfoPermissions;
  deps.roomOperations.memberLists['r1'] = [bobMember];
  deps.moderation.users['bob'] = const UserInfo(
    user: bob,
    status: UserPresence.online,
    bio: 'Lubi testy',
  );
  return deps;
}
