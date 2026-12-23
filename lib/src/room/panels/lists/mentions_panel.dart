import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść panelu „Wzmianki” (`/pokoj/<rid>/wzmianki`).
Widget mentionsPanel(BuildContext context, RoomPanelArgs args) =>
    MessageListPanel(
      args: args,
      panel: RoomPanelIds.mentions,
      kind: MessageListKind.mentions,
      title: context.l10n.roomPanelMentions,
      icon: RcIcons.at,
      empty: context.l10n.messageListEmptyMentions,
    );
