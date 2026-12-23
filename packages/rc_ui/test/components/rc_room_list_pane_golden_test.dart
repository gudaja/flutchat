@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_room_list_pane_test.dart' show rcRoomListPaneGoldenRows;
import 'wzorzec.dart';

RcRoomTile _room(
  String name, {
  IconData icon = RcIcons.hash,
  bool unread = false,
  bool selected = false,
  String? badge,
  RcPresence? presence,
}) => RcRoomTile(
  title: name,
  onTap: () {},
  icon: icon,
  presence: presence,
  avatarName: name,
  avatarKind: presence == null ? RcAvatarKind.room : RcAvatarKind.user,
  unread: unread,
  selected: selected,
  badge: badge,
  badgeVariant: RcBadgeVariant.danger,
);

void main() {
  goldenMatrixTests(
    'rc_room_list_pane',
    rcRoomListPaneGoldenRows,
    states: const [GoldenState.normal],
  );

  // Wycinek sidebar-lista (280×315): grupy i wiersze medium jak na serwerze
  // testowym.
  for (final id in ['light', 'dark']) {
    testWidgets('RcRoomListPane: wycinek wzorca, $id', (tester) async {
      await expectWzorzecGolden(
        tester,
        component: 'rc_room_list_pane',
        id: id,
        size: const Size(280, 315),
        builder: (context) => Material(
          type: MaterialType.transparency,
          child: RcRoomListPane(
            content: const SizedBox.shrink(),
            list: Column(
              children: [
                RcRoomGroupHeader(title: 'Channels', onToggle: () {}),
                _room('r-flutter-cors', icon: RcIcons.hashLock),
                _room('flutchat-private', icon: RcIcons.hashLock),
                _room('flutchat-history', selected: true),
                _room('flutchat-empty'),
                _room('flutchat-test'),
                _room('general', unread: true, badge: '1'),
                RcRoomGroupHeader(title: 'Direct messages', onToggle: () {}),
                _room(
                  'bob',
                  unread: true,
                  badge: '1',
                  presence: RcPresence.offline,
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
