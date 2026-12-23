import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/video_conf/video_conf_cubit.dart';
import 'package:flutchat/src/video_conf/video_conf_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart';

/// Przycisk rozmowy w nagłówku jak `useVideoCallRoomAction` z 9.1.2.
void main() {
  const me = Me(id: meId, username: 'anna', roles: ['user']);
  const permissions = Permissions({
    'call-management': {'user'},
  });

  VideoCallAction? action(
    RoomEntry entry, {
    Map<String, Object?> settings = const {},
  }) => videoCallAction(
    VideoConfState(
      capabilities: const VideoConferenceCapabilities(),
      settings: ServerSettings(settings),
    ),
    RoomRules(me: me, entry: entry, permissions: permissions),
  );

  final direct = roomEntry(
    rid: 'dm',
    type: RoomType.direct,
    uids: const [meId, 'u2'],
  );

  test('bez dostawcy i bez uprawnienia przycisku nie ma', () {
    expect(action(direct), VideoCallAction.allowed);
    expect(
      videoCallAction(
        const VideoConfState(),
        RoomRules(me: me, entry: direct, permissions: permissions),
      ),
      isNull,
    );
    expect(
      videoCallAction(
        const VideoConfState(capabilities: VideoConferenceCapabilities()),
        RoomRules(me: me, entry: direct, permissions: const Permissions({})),
      ),
      isNull,
    );
  });

  test('rozmowy wyłączone dla rodzaju pokoju (VideoConf_Enable_*)', () {
    expect(action(direct, settings: {'VideoConf_Enable_DMs': false}), isNull);
    expect(
      action(direct, settings: {'VideoConf_Enable_Channels': false}),
      VideoCallAction.allowed,
    );
    final channel = roomEntry();
    expect(
      action(channel, settings: {'VideoConf_Enable_Channels': false}),
      isNull,
    );
    final group = roomEntry(type: RoomType.privateGroup);
    expect(action(group, settings: {'VideoConf_Enable_Groups': false}), isNull);
    final team = channel.copyWith(room: channel.room!.copyWith(teamMain: true));
    expect(
      action(team, settings: {'VideoConf_Enable_Channels': false}),
      VideoCallAction.allowed,
      reason: 'zespół ma własne ustawienie',
    );
    expect(action(team, settings: {'VideoConf_Enable_Teams': false}), isNull);
  });
}
